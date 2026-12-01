#!/usr/bin/env bash
# Runs one branch's SQL tests in a throwaway copy of the local database.
# The shared `postgres` database is only read. LOCAL SUPABASE ONLY.
#
#   scripts/db-scratch.sh <worktree-path-or-branch>
set -euo pipefail

container=${SUPABASE_DB_CONTAINER:-supabase_db_Moist}
repo=$(cd "$(dirname "$0")/.." && pwd)

die() { echo "db-scratch: $*" >&2; exit 1; }

[ $# -eq 1 ] || die "usage: $0 <worktree-path-or-branch>"

db="scratch_$(date +%s)_$$_$RANDOM"
tmp=$(mktemp -d)
cleanup() {
    docker exec -e PGOPTIONS=-cclient_min_messages=warning "$container" \
        dropdb -U supabase_admin --force --if-exists "$db" ||
        echo "db-scratch: could not drop $db, drop it by hand" >&2
    rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# A directory is used as it is. A branch uses its worktree, uncommitted files
# included, or else its last commit.
if [ -d "$1/supabase" ]; then
    source_dir=$(cd "$1" && pwd)
else
    git -C "$repo" rev-parse --verify --quiet "refs/heads/$1" >/dev/null ||
        die "no worktree or branch called $1"
    source_dir=$(git -C "$repo" worktree list --porcelain |
        awk -v ref="branch refs/heads/$1" '/^worktree /{dir=substr($0,10)} $0==ref{print dir}')
    if [ -z "$source_dir" ]; then
        source_dir=$tmp
        git -C "$repo" archive "refs/heads/$1" supabase | tar -x -C "$tmp"
    fi
fi
echo "db-scratch: $db from $source_dir"

run_sql() { docker exec -i "$container" psql -U "$1" -d "$db" -v ON_ERROR_STOP=1 -q "${@:2}"; }

# `createdb -T postgres` needs the shared database to have no connections, which
# the running stack never allows, so copy it with a dump.
docker exec "$container" createdb -U supabase_admin -O postgres -T template0 "$db"
docker exec "$container" pg_dump -U supabase_admin -d postgres |
    run_sql supabase_admin >/dev/null

# Cascading deletes fire in the order foreign keys were created, and a restore
# creates them by name. Recreate them in the shared database's order.
docker exec "$container" psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -qAt \
    -c "set search_path = ''" \
    -c "select format('alter table %s drop constraint %I; alter table %1\$s add constraint %2\$I %3\$s;',
            conrelid::regclass, conname, pg_get_constraintdef(oid))
        from pg_constraint where contype = 'f' and conparentid = 0 order by oid" |
    run_sql supabase_admin --single-transaction

applied=$(echo 'select version from supabase_migrations.schema_migrations' |
    run_sql supabase_admin -At)

# Versions in the shared database that have not reached main came from a branch.
# The copy carries them, and a changed file with that version is not run again.
main_files=$(git -C "$repo" ls-tree --name-only main supabase/migrations/)
for version in $applied; do
    grep -q "/${version}_" <<<"$main_files" ||
        echo "db-scratch: WARNING: shared database has $version, which is not on main" >&2
done

export LC_ALL=C
for file in "$source_dir"/supabase/migrations/*.sql; do
    name=$(basename "$file")
    grep -qxF "${name%%_*}" <<<"$applied" && continue
    # Roles and server settings belong to the whole server, not the scratch copy.
    # shortcut: only catches a statement at the start of a line; SQL built inside
    # a function body or a GRANT of one role to another gets through.
    if grep -qiE '^[[:space:]]*(\\c|(create|alter|drop)[[:space:]]+(role|user|database)[[:space:]]|alter[[:space:]]+system)' "$file"; then
        die "$name changes roles, databases or server settings and would reach the shared stack"
    fi
    echo "db-scratch: apply $name"
    run_sql postgres --single-transaction <"$file" >/dev/null ||
        die "migration failed: $name ('already exists' means the shared database already has it)"
done

for file in "$source_dir"/supabase/tests/*.sql; do
    [ -e "$file" ] || die "no SQL tests in $source_dir/supabase/tests"
    echo "db-scratch: test $(basename "$file")"
    run_sql postgres <"$file" >/dev/null || die "test failed: $(basename "$file")"
done

echo "db-scratch: all SQL tests passed"
