"""Require source repositories to be archival-only before qualified release."""
import argparse
import pathlib
import unittest
import yaml

def validate_document(doc):
    if not isinstance(doc,dict) or set(doc.get("on") or {})!={"workflow_dispatch"}:
        raise ValueError("private workflow has non-manual or malformed trigger")
    jobs=doc.get("jobs")
    if not isinstance(jobs,dict) or not jobs:
        raise ValueError("private workflow job definition malformed")
    for job in jobs.values():
        if not isinstance(job,dict) or job.get("if") not in ("${{ false }}", "false"):
            raise ValueError("private workflow job is not hard-disabled")
        if "uses" in job:
            raise ValueError("private workflow contains reusable job")
    return True

def inspect(root):
    d=root/".github"/"workflows"
    if not d.is_dir() or d.is_symlink() or (root/".github").is_symlink():
        raise ValueError("private workflow inventory missing or linked")
    files=sorted(d.iterdir())
    if not files:
        raise ValueError("private workflow inventory empty")
    for p in files:
        if p.is_symlink() or not p.is_file() or p.suffix not in (".yml",".yaml"):
            raise ValueError("unexpected private workflow inventory entry")
        if p.stat().st_size>256*1024:
            raise ValueError("private workflow exceeds size bound")
        validate_document(yaml.load(p.read_text(encoding="utf-8"),Loader=yaml.BaseLoader))
    print("PRIVATE_SOURCE_ARCHIVAL_POLICY_PASS",len(files),"hard-disabled workflow files")

class SyntheticTests(unittest.TestCase):
    def test_disabled(self):
        self.assertTrue(validate_document({"on":{"workflow_dispatch":None},"jobs":{"a":{"if":"${{ false }}"}}}))
    def test_bad_triggers(self):
        for bad in ("push","pull_request","schedule","workflow_run","repository_dispatch"):
            with self.assertRaises(ValueError):
                validate_document({"on":{"workflow_dispatch":None,bad:None},"jobs":{"a":{"if":"false"}}})
    def test_nonliteral_condition(self):
        for bad in (None,"true","${{ inputs.confirm }}","${{ false || always() }}"):
            with self.assertRaises(ValueError):validate_document({"on":{"workflow_dispatch":None},"jobs":{"a":{"if":bad}}})
    def test_reusable_job(self):
        with self.assertRaises(ValueError):validate_document({"on":{"workflow_dispatch":None},"jobs":{"a":{"if":"false","uses":"other/repo/.github/workflows/build.yml@main"}}})
if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--source",type=pathlib.Path)
    p.add_argument("--self-test",action="store_true")
    a=p.parse_args()
    if a.self_test:
        if not unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(SyntheticTests)).wasSuccessful(): raise SystemExit(1)
    elif a.source:inspect(a.source)
    else:p.error("provide --source or --self-test")
