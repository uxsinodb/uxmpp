CREATE OR REPLACE FUNCTION ux_catalog.alter_columnar_table_reset(
    table_name regclass,
    chunk_group_row_limit bool DEFAULT false,
    stripe_row_limit bool DEFAULT false,
    compression bool DEFAULT false,
    compression_level bool DEFAULT false)
    RETURNS void
    LANGUAGE pluxsql AS
$alter_columnar_table_reset$
declare
  noop BOOLEAN := true;
  cmd  TEXT    := ux_catalog.concat('ALTER TABLE ', table_name::text, ' RESET (');
begin
  if (chunk_group_row_limit) then
    if (not noop) then cmd := ux_catalog.concat(cmd, ', '); end if;
    cmd := ux_catalog.concat(cmd, 'columnar.chunk_group_row_limit');
    noop := false;
  end if;
  if (stripe_row_limit) then
    if (not noop) then cmd := ux_catalog.concat(cmd, ', '); end if;
    cmd := ux_catalog.concat(cmd, 'columnar.stripe_row_limit');
    noop := false;
  end if;
  if (compression) then
    if (not noop) then cmd := ux_catalog.concat(cmd, ', '); end if;
    cmd := ux_catalog.concat(cmd, 'columnar.compression');
    noop := false;
  end if;
  if (compression_level) then
    if (not noop) then cmd := ux_catalog.concat(cmd, ', '); end if;
    cmd := ux_catalog.concat(cmd, 'columnar.compression_level');
    noop := false;
  end if;
  cmd := ux_catalog.concat(cmd, ')');
  if (not noop) then
    execute cmd;
  end if;
  return;
end;
$alter_columnar_table_reset$;

COMMENT ON FUNCTION ux_catalog.alter_columnar_table_reset(
    table_name regclass,
    chunk_group_row_limit bool,
    stripe_row_limit bool,
    compression bool,
    compression_level bool)
IS 'reset on or more options on a columnar table to the system defaults';
