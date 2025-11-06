CREATE OR REPLACE FUNCTION ux_catalog.alter_columnar_table_set(
    table_name regclass,
    chunk_group_row_limit int DEFAULT NULL,
    stripe_row_limit int DEFAULT NULL,
    compression name DEFAULT null,
    compression_level int DEFAULT NULL)
    RETURNS void
    LANGUAGE pluxsql AS
$alter_columnar_table_set$
declare
  noop BOOLEAN := true;
  cmd  TEXT    := ux_catalog.concat('ALTER TABLE ', table_name::text, ' SET (');
begin
  if (chunk_group_row_limit is not null) then
    if (not noop) then cmd := ux_catalog.concat(cmd, ', '); end if;
    cmd := ux_catalog.concat(cmd, 'columnar.chunk_group_row_limit=', chunk_group_row_limit);
    noop := false;
  end if;
  if (stripe_row_limit is not null) then
    if (not noop) then cmd := ux_catalog.concat(cmd, ', '); end if;
    cmd := ux_catalog.concat(cmd, 'columnar.stripe_row_limit=', stripe_row_limit);
    noop := false;
  end if;
  if (compression is not null) then
    if (not noop) then cmd := ux_catalog.concat(cmd, ', '); end if;
    cmd := ux_catalog.concat(cmd, 'columnar.compression=', compression);
    noop := false;
  end if;
  if (compression_level is not null) then
    if (not noop) then cmd := ux_catalog.concat(cmd, ', '); end if;
    cmd := ux_catalog.concat(cmd, 'columnar.compression_level=', compression_level);
    noop := false;
  end if;
  cmd := ux_catalog.concat(cmd, ')');
  if (not noop) then
    execute cmd;
  end if;
  return;
end;
$alter_columnar_table_set$;

COMMENT ON FUNCTION ux_catalog.alter_columnar_table_set(
    table_name regclass,
    chunk_group_row_limit int,
    stripe_row_limit int,
    compression name,
    compression_level int)
IS 'set one or more options on a columnar table, when set to NULL no change is made';
