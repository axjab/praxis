"""Tests for Agent Architect's scan script, run against its audit fixture."""

from pathlib import Path
import subprocess
import sys
import unittest

SKILL = Path(__file__).resolve().parent.parent / "skills" / "agent-architect"
FIXTURE = SKILL / "evals" / "audit-bill-ops-agent" / "files" / "bill-ops"


class ScanFixtureTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        result = subprocess.run([sys.executable, "-I", str(SKILL / "scripts" / "scan.py"), str(FIXTURE)],
                                capture_output=True, text=True, check=True)
        cls.report = result.stdout

    def test_flags_planted_flaws(self):
        for expected in [
            "persona/attribution: `You are **Penny**`",
            "external URL in the always-loaded entry file: https://github.com/example/money-ops",
            "`AGENTS.md:11` /home/sam/projects/money-ops",
            "`.mcp.json:7` https://ledger.example.net",
            "`LEDGER_API_URL` (",
            "NOT in README",
            "`bin/bill-index`: UNROUTED",
            "messages the user only",
            "AGENTS.md has a session-start instruction",
            "MCP servers both enabled and disabled: ['ledger']",
            "`bin/check-env:5` may restrict what the data dir holds",
        ]:
            self.assertIn(expected, self.report)

    def test_reports_routed_script_without_flag(self):
        self.assertIn("`bin/add-bill`: routed", self.report)
        self.assertIn("`modes/add-bill/CONTEXT.md`: Inputs/Process/Outputs/Check present", self.report)


if __name__ == "__main__":
    unittest.main()
