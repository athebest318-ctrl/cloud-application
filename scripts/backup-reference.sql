COPY (
    SELECT id, description, created_at AT TIME ZONE 'UTC' AS created_at_utc
    FROM lr44_lab.backup_test ORDER BY id
) TO STDOUT WITH (FORMAT CSV, HEADER TRUE);
