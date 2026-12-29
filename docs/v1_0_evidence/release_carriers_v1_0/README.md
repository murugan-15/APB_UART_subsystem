# Retained v1.0 evidence carriers

These six report files are byte-for-byte copies of the previously retained passing
formal, review, and Basys 3 reports. Their original `# commit:` stamps are preserved.

`manifest.json` records each report digest, original report commit, and the method
input selector/fingerprint at the source checkpoint. `scripts/cut_check.py` verifies
the file digest, report verdict, tool record, original-to-current method fingerprint,
and checkpoint-to-current method fingerprint before accepting a tag.

The carrier directory exists because these reports are external evidence and are not
recreated by a clean GitHub checkout. The full workflow now runs the external-evidence
preflight before starting the expensive release cut. A missing, altered, or stale
carrier stops before simulations and mutation jobs begin.
