package com.iqtunnel.xray;

/**
 * Java-side reservation of the single managed libXray process state.
 * An older service instance never releases a newer lease. A failed cleanup
 * retains the exact lease. This is not proof of native worker termination.
 */
public final class NativeLifecycleGate<T> {
    public static final class Lease<T> {
        private final T owner;
        private final long generation;
        private Lease(T owner, long generation) {
            this.owner = owner;
            this.generation = generation;
        }
        public long generation() { return generation; }
    }

    private Lease<T> current;
    private long highestGeneration;

    public synchronized Lease<T> claim(T owner, long generation) {
        if (owner == null || generation <= highestGeneration || current != null) return null;
        highestGeneration = generation;
        current = new Lease<>(owner, generation);
        return current;
    }

    public synchronized boolean owns(Lease<T> lease) {
        return lease != null && current == lease;
    }

    public synchronized boolean release(Lease<T> lease, boolean cleaned) {
        if (!cleaned || !owns(lease)) return false;
        current = null;
        return true;
    }

    public synchronized boolean isVacant() { return current == null; }
}
