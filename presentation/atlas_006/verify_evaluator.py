"""Fresh native extraction and actual shipped ES-006 launcher verification."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "presentation/exhibition"))
import portable_launcher_probe
import verify_evaluator as retained

portable_launcher_probe.SCRIPT = "res://tests/environmental006_portable.gd"

if __name__ == "__main__":
    retained.main()
