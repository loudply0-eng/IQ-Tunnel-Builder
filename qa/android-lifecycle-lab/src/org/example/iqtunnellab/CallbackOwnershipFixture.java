package org.example.iqtunnellab;

import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

/** Synthetic callback-ownership model on real Android's main Looper.
 * Not the private production plugin, not a network or transport test.
 */
final class CallbackOwnershipFixture {
    private static void require(boolean value, String message) {
        if (!value) throw new AssertionError(message);
    }
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final class Result {
        int successes, failures;
        void complete(boolean ok) {
            require(Looper.myLooper() == Looper.getMainLooper(), "Not main Looper");
            if (ok) successes++; else failures++;
        }
    }
    private static final class LegacyModel {
        Result callback;
        void request(Result result) { callback = result; }
        void terminal() { callback.complete(true); callback = null; }
    }
    private static final class GuardModel {
        Result pending;
        Object generation;
        Object begin(Result result) {
            if (pending != null) { result.complete(false); return null; }
            pending = result;
            generation = new Object();
            return generation;
        }
        void terminal(Object token, boolean ok) {
            if (token == null || token != generation) return;
            Result result = pending;
            pending = null;
            generation = null;
            result.complete(ok);
        }
        Object start(Result result, boolean consent, boolean launcherThrows) {
            Object token = begin(result);
            if (token == null) return null;
            try {
                fakeLaunch(consent, launcherThrows);
                return token;
            } catch (IllegalStateException expected) {
                terminal(token, false);
                return null;
            }
        }
        private void fakeLaunch(boolean consent, boolean throwsNow) {
            // Both synthetic branches share the same ownership; neither touches Android VPN.
            if (throwsNow) throw new IllegalStateException(consent ? "consent" : "start");
        }
    }
    private static void onMain(Runnable body, long delayMs) throws Exception {
        CountDownLatch done = new CountDownLatch(1);
        AtomicReference<Throwable> error = new AtomicReference<>();
        require(MAIN.postDelayed(() -> {
            try {
                require(Looper.myLooper() == Looper.getMainLooper(), "Not main Handler");
                body.run();
            } catch (Throwable failure) { error.set(failure); }
            finally { done.countDown(); }
        }, delayMs), "Cannot schedule synthetic callback");
        require(done.await(10, TimeUnit.SECONDS), "Synthetic callback timed out");
        if (error.get() != null) throw new AssertionError("Main Handler assertion failed", error.get());
    }
    static void run(Bundle receipt) throws Exception {
        // Negative control: older unowned callback slot loses the first request.
        LegacyModel legacy = new LegacyModel();
        Result lost = new Result(), overwritten = new Result();
        onMain(() -> { legacy.request(lost); legacy.request(overwritten); }, 0);
        onMain(legacy::terminal, 100);
        require(lost.successes == 0 && lost.failures == 0 && overwritten.successes == 1,
                "Negative control did not reproduce overwritten result");
        receipt.putString("callback_negative_control", "PASS");

        for (boolean consent : new boolean[]{false, true}) {
            GuardModel guarded = new GuardModel();
            Result first = new Result(), second = new Result(), third = new Result();
            AtomicReference<Object> old = new AtomicReference<>(), next = new AtomicReference<>();
            onMain(() -> {
                old.set(guarded.start(first, consent, false));
                require(old.get() != null, "First request refused");
                require(guarded.start(second, consent, false) == null, "Concurrent request admitted");
                require(second.failures == 1 && first.successes == 0 && first.failures == 0,
                        "First callback not retained or busy result wrong");
            }, 0);
            onMain(() -> {
                guarded.terminal(old.get(), true);
                guarded.terminal(old.get(), false);
                require(first.successes == 1 && first.failures == 0 && guarded.pending == null,
                        "First terminal not exactly once");
                next.set(guarded.start(third, consent, false));
                require(next.get() != null && next.get() != old.get(), "No new generation after terminal");
                guarded.terminal(old.get(), true);
                require(guarded.pending == third && third.successes == 0 && third.failures == 0,
                        "Stale callback cleared newer generation");
            }, 100);
            onMain(() -> {
                guarded.terminal(next.get(), true);
                require(third.successes == 1 && third.failures == 0 && guarded.pending == null,
                        "New generation not completed");
                Result throwResult = new Result(), afterThrow = new Result();
                require(guarded.start(throwResult, consent, true) == null && throwResult.failures == 1
                        && guarded.pending == null, "Synchronous failure left ownership");
                Object token = guarded.start(afterThrow, consent, false);
                require(token != null, "Request after failure refused");
                guarded.terminal(token, false);
                require(afterThrow.failures == 1 && guarded.pending == null, "Terminal failure left ownership");
                if (consent) {
                    Result denied = new Result(), afterDenied = new Result();
                    Object deniedToken = guarded.start(denied, true, false);
                    require(deniedToken != null, "Consent request refused");
                    guarded.terminal(deniedToken, false);
                    require(denied.failures == 1 && guarded.pending == null, "Consent denial left ownership");
                    Object recovered = guarded.start(afterDenied, true, false);
                    require(recovered != null, "Request after consent denial refused");
                    guarded.terminal(deniedToken, true);
                    require(guarded.pending == afterDenied, "Stale consent callback cleared recovery");
                    guarded.terminal(recovered, true);
                    require(afterDenied.successes == 1, "Consent recovery not completed");
                }
            }, 100);
        }
        receipt.putString("callback_second_refused", "PASS");
        receipt.putString("callback_first_once", "PASS");
        receipt.putString("callback_next_after_terminal", "PASS");
        receipt.putString("callback_launch_failure_releases", "PASS");
        receipt.putString("callback_stale_ignored", "PASS");
    }
}
