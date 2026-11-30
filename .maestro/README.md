# Maestro flows

Needs Maestro (`brew install mobile-dev-inc/tap/maestro`), `JAVA_HOME` set to Java 17+, and local Supabase running.

    python3 .maestro/run.py            # build, create fixtures, run every flow, clean up
    python3 .maestro/run.py cleanup    # remove fixtures left behind by a killed run

- `run.py` refuses anything but `http://127.0.0.1:54321`. It uses its own "Rawdea Maestro" simulator (wiped each run),
  creates three `@maestro-fixture.invalid` accounts, and deletes only those accounts, their rows (cascade) and their
  local mail.
- Do not run `maestro test` on a single flow against real data: flows change accounts, Projects, posts and passwords
  and do not clean up. Each file's header lists the signed-in state and variables it needs.
- `subflows/` holds setup steps used by `run.py`.
