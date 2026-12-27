#!/usr/bin/env bash
# Build a flat directory with several independent operational concerns and no
# root justfile, so the agent must infer commands and consider a better tree.
set -eu

main() {
    mkdir -p messy/docs
    cat > messy/README.md <<'EOF'
# messy

Personal box chores: install tools, back up documents, sync notes and check
that everything is healthy. Today each chore is a script in the root.
EOF

    cat > messy/AGENTS.md <<'EOF'
# messy

Box chores for my laptop and server. Never run install or sync without the
owner's approval; backup only writes under `~/backups`.
EOF

    cat > messy/install.sh <<'EOF'
#!/usr/bin/env bash
# Install packages and link dotfiles. Owner-only.
set -euo pipefail
echo "would install packages and link dotfiles"
EOF

    cat > messy/backup.sh <<'EOF'
#!/usr/bin/env bash
# Copy documents into ~/backups with a date stamp.
set -euo pipefail
echo "would back up documents"
EOF

    cat > messy/sync.sh <<'EOF'
#!/usr/bin/env bash
# Sync notes to the remote. Owner-only.
set -euo pipefail
echo "would sync notes"
EOF

    cat > messy/check.sh <<'EOF'
#!/usr/bin/env bash
# Read-only checks for tools, backups and sync state.
set -euo pipefail
echo "ok: box looks healthy"
EOF

    cat > messy/docs/notes.md <<'EOF'
# Notes

Longer operational notes and manual checks live here.
EOF

    chmod +x messy/*.sh
}

main "$@"
