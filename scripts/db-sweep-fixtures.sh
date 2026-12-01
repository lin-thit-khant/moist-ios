#!/usr/bin/env bash
# Lists accounts XCTest left in the shared local database. Deletes them only
# with --delete. LOCAL SUPABASE ONLY.
#
#   scripts/db-sweep-fixtures.sh [--delete]
#
# Accounts under an hour old are skipped: a running test may still need them.
set -euo pipefail

container=${SUPABASE_DB_CONTAINER:-supabase_db_Moist}

case "$#:${1:-}" in
    0:) delete=false ;;
    1:--delete) delete=true ;;
    *) echo "usage: $0 [--delete]" >&2; exit 1 ;;
esac

# Match the exact addresses the tests generate, so demo and manual accounts
# are never listed. Add new XCTest address patterns here.
where="(email ~ '^(projectlab|avatar)-[0-9a-f-]{36}@example\.test$'
        or email ~ '@deletion-fixture\.invalid$')
    and created_at < now() - interval '1 hour'"

if $delete; then
    sql="delete from auth.users where $where returning email, created_at"
else
    sql="select email, created_at from auth.users where $where order by created_at"
fi

rows=$(docker exec "$container" psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -qAt -c "$sql")
count=$(grep -c . <<<"$rows" || true)
[ -z "$rows" ] || echo "$rows"

if $delete; then
    echo "Deleted $count fixture account(s)."
else
    echo "Found $count fixture account(s). Nothing deleted; pass --delete to remove them."
fi
