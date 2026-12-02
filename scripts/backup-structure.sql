COPY (
    SELECT ordinal_position, column_name, data_type, is_nullable, is_identity,
           identity_generation, character_maximum_length, column_default
    FROM information_schema.columns
    WHERE table_schema='lr44_lab' AND table_name='backup_test'
    ORDER BY ordinal_position
) TO STDOUT WITH (FORMAT CSV, HEADER TRUE);
