"""Synthetic publication transaction model: no filesystem, network or secrets.

This is not deployable code. Fake state stands in for verified server state;
real adapters must independently prove locking and no-clobber semantics.
"""
from dataclasses import dataclass


@dataclass(frozen=True)
class Manifest:
    build: int
    digest: str
    verified: bool = True


class Rejected(RuntimeError):
    pass


class FakeChannel:
    def __init__(self, baseline, artifact=None):
        self.manifest = baseline
        self.artifact = artifact
        self.exclusive = True
        self.no_clobber = True
        self.fail_readback = False
        self.concurrent = None
        self.foreign_after_activate = None
        self.activation_count = 0

    def promote(self, expected, candidate, candidate_digest):
        if not self.exclusive or not self.no_clobber:
            raise Rejected("authority not proven")
        if (self.manifest != expected or not expected.verified
                or expected.build != 17 or not candidate.verified
                or candidate.build != 18 or candidate.digest != candidate_digest):
            raise Rejected("baseline/candidate invalid")
        if self.artifact is not None and self.artifact != candidate.digest:
            raise Rejected("immutable destination conflict")
        self.artifact = candidate.digest
        if self.concurrent is not None:
            self.manifest = self.concurrent
        if self.manifest != expected or not self.exclusive:
            raise Rejected("baseline changed before activation")
        self.manifest = candidate
        self.activation_count += 1
        if self.foreign_after_activate is not None:
            self.manifest = self.foreign_after_activate
        if self.fail_readback or self.manifest != candidate:
            if not self.exclusive or self.manifest != candidate:
                raise Rejected("rollback authority lost")
            self.manifest = expected
            raise Rejected("readback failed; baseline restored")
        return self.manifest


def tests():
    a = Manifest(17, "old")
    b = Manifest(18, "new")
    c = Manifest(19, "foreign")

    def rejected(state, reason, base=a, candidate=b, digest="new"):
        try:
            state.promote(base, candidate, digest)
        except Rejected as exc:
            assert reason in str(exc), str(exc)
        else:
            raise AssertionError("transaction accepted unexpectedly")

    s = FakeChannel(a)
    assert s.promote(a, b, "new") == b and s.activation_count == 1
    s = FakeChannel(a, artifact="new")
    assert s.promote(a, b, "new") == b
    s = FakeChannel(a, artifact="wrong")
    rejected(s, "immutable")
    assert s.manifest == a and s.artifact == "wrong"
    s = FakeChannel(c)
    rejected(s, "baseline")
    assert s.manifest == c and s.activation_count == 0
    invalid = Manifest(17, "old", False)
    s = FakeChannel(invalid)
    rejected(s, "invalid", base=invalid)
    assert s.activation_count == 0
    s = FakeChannel(a)
    rejected(s, "invalid", digest="wrong")
    assert s.activation_count == 0
    s = FakeChannel(a)
    s.exclusive = False
    rejected(s, "authority")
    assert s.manifest == a
    s = FakeChannel(a)
    s.no_clobber = False
    rejected(s, "authority")
    assert s.manifest == a
    s = FakeChannel(a)
    s.concurrent = c
    rejected(s, "baseline changed")
    assert s.manifest == c and s.activation_count == 0
    s = FakeChannel(a)
    s.fail_readback = True
    rejected(s, "baseline restored")
    assert s.manifest == a and s.artifact == "new"
    s = FakeChannel(a)
    s.foreign_after_activate = c
    rejected(s, "rollback authority lost")
    assert s.manifest == c
    print("PASS: 11 synthetic state-machine cases; no real publication adapter")


if __name__ == "__main__":
    tests()
