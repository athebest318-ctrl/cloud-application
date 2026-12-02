-- Recovery of the missing teaching schema from preserved lab records only.
-- Existing lr44_lab.backup_test and public.backup_test are never overwritten.
BEGIN;
DO $$
BEGIN
    IF to_regclass('lr44_lab.backup_test') IS NOT NULL THEN
        RAISE NOTICE 'Existing lr44_lab.backup_test retained';
        RETURN;
    END IF;
    IF to_regclass('public.backup_test') IS NULL THEN
        RAISE EXCEPTION 'Missing preserved teaching records; prepare LR44 first';
    END IF;
    CREATE SCHEMA IF NOT EXISTS lr44_lab;
    CREATE TABLE lr44_lab.backup_test (
        id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
        description VARCHAR(200) NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
    );
    INSERT INTO lr44_lab.backup_test(id, description, created_at)
        OVERRIDING SYSTEM VALUE
        SELECT id, description, created_at AT TIME ZONE 'UTC'
        FROM public.backup_test ORDER BY id;
    PERFORM setval(pg_get_serial_sequence('lr44_lab.backup_test','id'),
        greatest(coalesce(max(id),0),1), count(*) > 0) FROM lr44_lab.backup_test;
END $$;
COMMIT;
