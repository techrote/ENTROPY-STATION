"""Reproduce interrupted/concurrent staging and extraction of a running engine."""
from __future__ import annotations
from concurrent.futures import ThreadPoolExecutor
import io
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools/physical"))
from install_dependencies import extract_archive


class DependencyConcurrencyTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="es dependency concurrency ")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.archive = self.root / "dependency.zip"
        self.destination = self.root / "engine cache"

    def archive_bytes(self, payload):
        with zipfile.ZipFile(self.archive, "w", compression=zipfile.ZIP_STORED) as archive:
            archive.writestr("engine", payload)

    def test_parallel_installers_publish_complete_identical_payloads(self):
        payload = bytes(range(256)) * 8192
        self.archive_bytes(payload)
        with ThreadPoolExecutor(max_workers=4) as pool:
            list(pool.map(lambda _: extract_archive(self.archive, self.destination), range(12)))
        self.assertEqual((self.destination / "engine").read_bytes(), payload)
        self.assertEqual(sorted(p.name for p in self.destination.iterdir()), ["engine"])

    def test_independent_installers_share_the_cache_publication_lock(self):
        payload = bytes(range(256)) * 8192
        self.archive_bytes(payload)
        script = ("import sys; from pathlib import Path; "
                  "sys.path.insert(0, sys.argv[1]); "
                  "from install_dependencies import extract_archive; "
                  "extract_archive(Path(sys.argv[2]), Path(sys.argv[3]))")
        command = [sys.executable, "-c", script, str(Path(__file__).resolve().parents[2] / "tools/physical"),
                   str(self.archive), str(self.destination)]
        children = [subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE) for _ in range(4)]
        try:
            for child in children:
                stdout, stderr = child.communicate(timeout=30)
                self.assertEqual(child.returncode, 0, (stdout, stderr))
        finally:
            for child in children:
                if child.poll() is None:
                    child.kill()
                    child.wait(timeout=5)
        self.assertEqual((self.destination / "engine").read_bytes(), payload)
        self.assertEqual(sorted(p.name for p in self.destination.iterdir()), ["engine"])

    def test_interrupted_member_never_truncates_previous_dependency(self):
        self.archive_bytes(b"replacement bytes")
        self.destination.mkdir()
        target = self.destination / "engine"
        target.write_bytes(b"previous authenticated bytes")
        real_open = zipfile.ZipFile.open

        class InterruptedStream(io.BytesIO):
            def read(self, count=-1):
                if self.tell():
                    raise OSError("simulated interrupted archive read")
                return super().read(3)

        def interrupted_open(archive, name, *args, **kwargs):
            with real_open(archive, name, *args, **kwargs) as source:
                return InterruptedStream(source.read())

        with patch.object(zipfile.ZipFile, "open", interrupted_open):
            with self.assertRaisesRegex(OSError, "interrupted"):
                extract_archive(self.archive, self.destination)
        self.assertEqual(target.read_bytes(), b"previous authenticated bytes")
        self.assertEqual(sorted(p.name for p in self.destination.iterdir()), ["engine"])

    @unittest.skipUnless(sys.platform.startswith("linux"), "Linux executable-write exclusion regression")
    def test_staging_while_the_exact_executable_runs(self):
        self.destination.mkdir()
        executable = self.destination / "engine"
        shutil.copy2(sys.executable, executable)
        with zipfile.ZipFile(self.archive, "w") as archive:
            archive.write(executable, "engine")
        child = subprocess.Popen([str(executable), "-c", "import time; print('READY', flush=True); time.sleep(20)"], stdout=subprocess.PIPE, text=True,
                                 env={**os.environ, "PYTHONHOME": sys.base_prefix})
        self.addCleanup(lambda: child.stdout.close())
        self.addCleanup(lambda: child.wait(timeout=5))
        self.addCleanup(child.terminate)
        self.assertEqual(child.stdout.readline().strip(), "READY")
        original_inode = executable.stat().st_ino
        with self.assertRaises(OSError) as failure:
            with executable.open("wb"):
                pass
        self.assertEqual(failure.exception.errno, 26)
        extract_archive(self.archive, self.destination)
        self.assertEqual(executable.stat().st_ino, original_inode)
        self.assertIsNone(child.poll())
        self.assertTrue(os.access(executable, os.X_OK))


if __name__ == "__main__":
    unittest.main()
