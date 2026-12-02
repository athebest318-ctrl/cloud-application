#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_DIR="${CLOUDAPP_DEPLOY_DIR:-$(dirname "$SOURCE_DIR")}"
[[ $# -eq 1 ]] || { echo "Usage: $0 <verification-directory>" >&2; exit 2; }
CHECK_DIR=$(realpath -e "$1")
[[ -d "$CHECK_DIR" ]] || { echo 'Verification directory not found' >&2; exit 1; }
cd "$DEPLOY_DIR"
RESULT_DIR=$(mktemp -d "$CHECK_DIR/run_XXXXXXXX")
REPORT_FILE="$RESULT_DIR/report.txt"
exec 3>&1
exec > >(tee "$REPORT_FILE" >&3) 2>&1
LOG_PID=$!
STAGE=initialization
finish() {
    rc=$?
    trap - EXIT
    if [[ $rc -ne 0 ]]; then echo "Overall result: FAIL (stage=$STAGE, exit=$rc)"; fi
    echo "Results: $RESULT_DIR"
    exec 1>&3 2>&3
    wait "$LOG_PID" || true
    exit "$rc"
}
trap finish EXIT
echo 'Cloud Application backup verification'
echo "Started: $(date --iso-8601=seconds)"
BACKUP_FILE="$CHECK_DIR/cloudapp_reference.dump"
STAGE=required-files
for name in cloudapp_reference.dump expected_records.csv expected_count.txt expected_structure.csv SHA256SUMS; do
    test -s "$CHECK_DIR/$name"
done
echo 'Required files: PASS'
STAGE=sha256
# Require exactly the four expected manifest entries; never follow arbitrary paths.
python3 - "$CHECK_DIR/SHA256SUMS" <<'PY'
import re, sys
expected={'cloudapp_reference.dump','expected_records.csv','expected_count.txt','expected_structure.csv'}
names=[]
for line in open(sys.argv[1],encoding='ascii'):
    match=re.fullmatch(r'[0-9a-fA-F]{64} [ *]([^\r\n]+)\n?',line)
    if not match: raise SystemExit('Invalid checksum manifest')
    names.append(match[1])
if len(names)!=4 or set(names)!=expected: raise SystemExit('Unexpected checksum entries')
PY
(cd "$CHECK_DIR" && sha256sum --strict -c SHA256SUMS)
echo 'SHA-256 verification: PASS'
STAGE=database-parameters
DB_USER=$(docker compose exec -T db printenv POSTGRES_USER)
DB_NAME=$(docker compose exec -T db sh -c 'printf "%s" "${POSTGRES_DB:-$POSTGRES_USER}"')
: "${DB_USER:?}" "${DB_NAME:?}"
STAGE=archive-inspection
docker compose exec -T db pg_restore --list < "$BACKUP_FILE" > "$RESULT_DIR/archive_contents.txt"
test -s "$RESULT_DIR/archive_contents.txt"
grep -q 'TABLE DATA lr44_lab backup_test' "$RESULT_DIR/archive_contents.txt"
echo 'Archive inspection: PASS'
STAGE=create-database
CHECK_DB="cloudapp_lr45_$(date -u +%Y%m%d_%H%M%S)_${RANDOM}"
[[ "$CHECK_DB" != "$DB_NAME" && "$CHECK_DB" == cloudapp_lr45_* ]]
docker compose exec -T db createdb -U "$DB_USER" -T template0 "$CHECK_DB"
printf '%s\n' "$CHECK_DB" > "$RESULT_DIR/database.txt"
echo "Verification database: $CHECK_DB"
STAGE=restore
START_NS=$(date +%s%N)
docker compose exec -T db pg_restore -U "$DB_USER" -d "$CHECK_DB" \
    --no-owner --no-privileges --exit-on-error --single-transaction --verbose \
    < "$BACKUP_FILE" > "$RESULT_DIR/restore.log" 2>&1
echo 'Control restore: PASS'
echo "Restore duration: $((($(date +%s%N)-START_NS)/1000000)) ms"
psql_check() { docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$CHECK_DB" "$@"; }
STAGE=record-count
psql_check -Atc 'SELECT count(*) FROM lr44_lab.backup_test;' > "$RESULT_DIR/actual_count.txt"
diff -u "$CHECK_DIR/expected_count.txt" "$RESULT_DIR/actual_count.txt"
echo 'Record count: PASS'
STAGE=data
psql_check < "$SOURCE_DIR/backup-reference.sql" > "$RESULT_DIR/actual_records.csv"
diff -u "$CHECK_DIR/expected_records.csv" "$RESULT_DIR/actual_records.csv"
echo 'Data verification: PASS'
STAGE=structure
psql_check < "$SOURCE_DIR/backup-structure.sql" > "$RESULT_DIR/actual_structure.csv"
diff -u "$CHECK_DIR/expected_structure.csv" "$RESULT_DIR/actual_structure.csv"
echo 'Structure verification: PASS'
STAGE=constraints
psql_check < "$SOURCE_DIR/verify-constraints.sql" > "$RESULT_DIR/constraints.log" 2>&1
for label in 'NOT NULL' 'Primary key' 'Identity'; do
    grep -Fq "$label verification: PASS" "$RESULT_DIR/constraints.log"
done
echo 'Constraints verification: PASS'
# Rollbacks must preserve the complete reference records, not just row count.
psql_check < "$SOURCE_DIR/backup-reference.sql" > "$RESULT_DIR/after_constraints.csv"
cmp "$CHECK_DIR/expected_records.csv" "$RESULT_DIR/after_constraints.csv"
echo 'Rollback data preservation: PASS'
echo 'Overall result: PASS'
echo "Finished: $(date --iso-8601=seconds)"
echo "Verification database retained: $CHECK_DB"
