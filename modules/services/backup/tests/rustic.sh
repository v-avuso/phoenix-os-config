#!/usr/bin/env bash
set -euo pipefail

rustic=${1:-rustic}
rustic=$(realpath "$(command -v "$rustic")")
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
cd "$scratch"

printf 'disposable trial credential\n' >password
printf '[global]\n' >rustic.toml
run() {
    "$rustic" -P "$scratch/rustic.toml" --no-cache --log-level warn \
        --repository "$scratch/repository" --password-file "$scratch/password" "$@"
}

mkdir -p project/ignored project/regenerable persistent
git init -q --initial-branch=main project
git -C project config user.name Fixture
git -C project config user.email fixture@example.invalid
printf 'ignored/\ntracked-setting\n' >project/.gitignore
printf '/.local/\n' >>project/.gitignore
printf 'live project\n' >project/readme
printf 'tracked despite ignore rule\n' >project/tracked-setting
printf 'valuable despite ignore rule\n' >project/ignored/valuable
printf 'regenerable\n' >project/ignored/cache
printf 'regenerable\n' >project/regenerable/cache
git -C project add .gitignore readme
git -C project add -f tracked-setting
git -C project commit -qm initial
mkdir project/.local
git init -q --initial-branch=main --separate-git-dir "$scratch/project/.local/embedded.git" project/embedded
printf 'embedded work\n' >project/embedded/note
git -C project/embedded add note
git -C project/embedded -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm embedded
git -C project worktree add -q -b feature "$scratch/worktree"
printf 'feature branch\n' >worktree/feature
git -C worktree add feature
git -C worktree commit -qm feature
printf 'staged edit\n' >>worktree/readme
git -C worktree add readme
printf 'unstaged edit\n' >>worktree/readme
printf 'untracked work\n' >worktree/draft
git -C worktree status --porcelain=v1 >expected-status
git -C worktree rev-parse HEAD >expected-head
dd if=/dev/zero of=persistent/duplicate-a bs=1M count=1 status=none
cp persistent/duplicate-a project/duplicate-b
printf 'delete in next revision\n' >persistent/to-delete
printf 'before the edit\n' >persistent/edit

cat >exceptions <<'EOF'
!ignored/
ignored/*
!ignored/valuable
!tracked-setting
!project/.local/
project/.local/*
!project/.local/embedded.git/
!project/.local/embedded.git/**
EOF

run init --set-compression 3
run cat config | jq -e '.version == 2 and .compression == 3' >/dev/null
backup() {
    run backup --json --one-file-system --git-ignore \
        --custom-ignorefile "$scratch/exceptions" --glob '!**/regenerable' \
        "$@" project worktree persistent
}
backup --time 2026-10-25T18:00 >first.json
jq -e '.summary.total_bytes_processed >= 2097152
    and .summary.data_added_files < .summary.total_bytes_processed
    and .summary.data_added_files_packed < .summary.data_added_files' first.json >/dev/null
backup --time 2026-11-01T18:00 >unchanged.json
jq -e '.summary.data_added_files == 0 and .summary.data_added_files_packed == 0
    and .summary.files_new == 0 and .summary.files_changed == 0' unchanged.json >/dev/null

run ls --recursive --json latest >included.json
jq -e 'index("project/.git/HEAD") and index("project/.git/worktrees/worktree/index")
    and index("project/readme") and index("project/ignored/valuable")
    and index("project/tracked-setting") and index("worktree/.git")
    and index("worktree/draft") and index("persistent/duplicate-a")
    and index("project/embedded/.git") and index("project/.local/embedded.git/refs/heads/main")
    and (index("project/ignored/cache") | not)
    and (index("project/regenerable/cache") | not)' included.json >/dev/null

touch one-file
run restore latest:worktree/draft "$scratch/one-file" >/dev/null
cmp worktree/draft one-file
run restore --no-ownership latest "$scratch/restored" >/dev/null
cmp project/ignored/valuable restored/project/ignored/valuable
cmp persistent/duplicate-a restored/persistent/duplicate-a
cmp worktree/readme restored/worktree/readme

# Exercise relocation after the original linked paths no longer exist.
mkdir originals
mv project worktree originals/
git -C restored/project worktree repair "$scratch/restored/worktree" 2>repair.log
git -C restored/project show-ref --verify --quiet refs/heads/main
git -C restored/project show-ref --verify --quiet refs/heads/feature
git -C restored/worktree rev-parse HEAD | cmp expected-head -
git -C restored/worktree status --porcelain=v1 | cmp expected-status -
git -C restored/project fsck --no-dangling
mv originals/project originals/worktree .

rm persistent/to-delete
printf 'after the edit\n' >persistent/edit
printf 'created\n' >persistent/new
backup --time 2026-11-08T18:00 >changed.json
jq -e '.summary.files_new == 1 and .summary.files_changed == 1
    and .summary.data_added_packed > 0' changed.json >/dev/null
run diff latest~1 latest | grep -Eq '^Files +: [0-9]+ =, 1 \+, 1 -, 1 M, 0 U$'

for stamp in 2026-11-15T18:00 2026-11-22T18:00 \
    2026-11-29T18:00 2026-11-29T20:30 2026-12-06T18:00
do
    backup --time "$stamp" >/dev/null
done
run --dry-run forget --json --keep-daily 2 --keep-weekly 3 \
    --forget-time 2026-12-09T20:30 >plan.json 2>plan.log
jq -e '[.[].items[] | select(.keep) | .snapshot.time[0:16]]
    == ["2026-12-06T18:00", "2026-11-29T20:30", "2026-11-22T18:00"]' plan.json >/dev/null
run forget --keep-daily 2 --keep-weekly 3 --forget-time 2026-12-09T20:30 --prune >/dev/null
run snapshots --json | jq -e '[.[].snapshots[]] | length == 3' >/dev/null
run check --read-data

printf 'Rustic trial passed (Git history and worktree, exclusions, deduplication, retention, integrity, two restores).\n'
