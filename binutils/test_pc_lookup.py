from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import pc_lookup


class PcLookupTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.labels = Path(self.temp.name) / "asm.labels"
        self.labels.write_text(
            "00000030: /next()\n"
            "00000018: /first().L1\n"
            "00000010: /first()\n"
            "00000020: boot.loop\n"
            "00000010: boot\n"
            "00000024: /first().L2\n",
            encoding="utf-8",
        )

    def test_unsorted_labels_local_labels_and_aliases(self):
        addresses, labels = pc_lookup.load_labels(self.labels)
        self.assertEqual(pc_lookup.lookup(0x24, addresses, labels),
                         (0x10, ["/first()", "boot"]))
        self.assertEqual(pc_lookup.lookup(0x30, addresses, labels),
                         (0x30, ["/next()"]))
        self.assertIsNone(pc_lookup.lookup(0x0F, addresses, labels))

    def test_command_line_hex_samples(self):
        result = subprocess.run(
            [sys.executable, pc_lookup.__file__, "--labels", str(self.labels),
             "18", "0x30"],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            "0x00000018: /first() | boot + 0x8",
            "0x00000030: /next() + 0x0",
        ])

    def test_stdin_samples_and_invalid_address(self):
        result = subprocess.run(
            [sys.executable, pc_lookup.__file__, "--labels", str(self.labels)],
            input="18\nnothex\n30\n", capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("invalid hexadecimal PC address", result.stderr)
        self.assertEqual(len(result.stdout.splitlines()), 2)

    def test_frequency_groups_offsets_and_sorts_counts(self):
        result = subprocess.run(
            [sys.executable, pc_lookup.__file__, "--labels", str(self.labels),
             "--frequency", "30", "18", "19", "31", "24"],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            " count  percent  label (matched samples)",
            "     3   60.00%  /first() | boot",
            "     2   40.00%  /next()",
        ])

    def test_frequency_stdin_ties_and_errors(self):
        command = [sys.executable, pc_lookup.__file__, "--labels", str(self.labels), "--frequency"]
        result = subprocess.run(command, input="30\n10\n31\n24\n", capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines()[1:], [
            "     2   50.00%  /first() | boot",
            "     2   50.00%  /next()",
        ])
        result = subprocess.run(command, input="10\nf\nnothex\n", capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("no preceding non-local label", result.stderr)
        self.assertIn("invalid hexadecimal PC address", result.stderr)
        self.assertEqual(result.stdout.splitlines()[1], "     1  100.00%  /first() | boot")

    def test_unmapped_and_out_of_range_pc(self):
        for value, expected in (("f", "no preceding"), ("100000000", "exceeds 32 bits")):
            with self.subTest(value=value):
                result = subprocess.run(
                    [sys.executable, pc_lookup.__file__, "--labels", str(self.labels), value],
                    capture_output=True, text=True,
                )
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(expected, result.stdout + result.stderr)

    def test_bad_labels_are_reported(self):
        for text, expected in (("bad line\n", "invalid label entry"),
                               ("00000010: only.local\n", "no non-local labels")):
            with self.subTest(text=text):
                self.labels.write_text(text, encoding="utf-8")
                with self.assertRaisesRegex(ValueError, expected):
                    pc_lookup.load_labels(self.labels)


if __name__ == "__main__":
    unittest.main()
