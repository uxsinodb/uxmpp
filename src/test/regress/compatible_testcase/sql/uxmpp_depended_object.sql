-- create the udf is_uxmpp_depended_object that is needed for the tests
CREATE OR REPLACE FUNCTION
    ux_catalog.is_uxmpp_depended_object(oid,oid)
    RETURNS bool
    LANGUAGE C
    AS 'uxmpp', $$is_uxmpp_depended_object$$;

-- execute tests in a separate namespace
CREATE SCHEMA uxmpp_dependend_object;
SET search_path TO uxmpp_dependend_object;

-- UX_CLASS VISIBILITY
-- check if we correctly determine whether a relation is uxmpp dependent or not.
CREATE TABLE no_hide_ux_class(relname text);
CREATE TABLE hide_ux_class(relname text);

-- create a relation that depends on noderole type which is a uxmpp object
CREATE TABLE uxmpp_depended_class(nrole noderole);

-- create a relation that depends on columnar access method which is a uxmpp object
CREATE TABLE uxmpp_depended_class2(id int);
SELECT alter_table_set_access_method('uxmpp_depended_class2', 'columnar');

-- create a relation that does not depend on uxmpp
CREATE TABLE uxmpp_independed_class(id int);

-- store all relations
SET uxmpp.hide_uxmpp_dependent_objects TO false;
INSERT INTO no_hide_ux_class SELECT relname FROM ux_class;

-- store all relations except uxmpp relations
SET uxmpp.hide_uxmpp_dependent_objects TO true;
INSERT INTO hide_ux_class SELECT relname FROM ux_class;

-- prove that some relations are hidden or not
SELECT relname,
       CASE
           WHEN relname IN
           (
               SELECT relname FROM no_hide_ux_class
               EXCEPT
               SELECT relname FROM hide_ux_class
           ) THEN true
           ELSE false
       END AS is_hidden
FROM (VALUES ('ux_dist_shard'), ('ux_dist_placement'), ('ux_type'), ('ux_proc'),
('uxmpp_depended_class'), ('uxmpp_depended_class2'), ('uxmpp_independed_class')) rels(relname);

-- UX_TYPE VISIBILITY
-- check if we correctly determine whether a type is uxmpp dependent or not.
CREATE TABLE no_hide_ux_type(typname text);
CREATE TABLE hide_ux_type(typname text);

-- create a type that depends on noderole type which is a uxmpp object
CREATE TYPE uxmpp_depended_type AS (nrole noderole);

-- create a relation that does not depend on uxmpp
CREATE TYPE uxmpp_independed_type AS (id int);

-- store all types
SET uxmpp.hide_uxmpp_dependent_objects TO false;
INSERT INTO no_hide_ux_type SELECT typname FROM ux_type;

-- store all types except uxmpp types
SET uxmpp.hide_uxmpp_dependent_objects TO true;
INSERT INTO hide_ux_type SELECT typname FROM ux_type;

-- prove that some types are hidden or not
SELECT typname,
       CASE
           WHEN typname IN
           (
               SELECT typname FROM no_hide_ux_type
               EXCEPT
               SELECT typname FROM hide_ux_type
           ) THEN true
           ELSE false
       END AS is_hidden
FROM (VALUES ('noderole'), ('_noderole'), ('int'), ('_int'),
('uxmpp_depended_type'), ('uxmpp_independed_type')) types(typname);

-- UX_AM VISIBILITY
-- check if we correctly determine whether an access method is uxmpp dependent or not.
CREATE TABLE no_hide_ux_am(amname text);
CREATE TABLE hide_ux_am(amname text);

-- store all access methods
SET uxmpp.hide_uxmpp_dependent_objects TO false;
INSERT INTO no_hide_ux_am SELECT amname FROM ux_am;

-- store all access methods except uxmpp access methods
SET uxmpp.hide_uxmpp_dependent_objects TO true;
INSERT INTO hide_ux_am SELECT amname FROM ux_am;

-- show all hidden access methods
SELECT amname AS hidden_am FROM no_hide_ux_am
EXCEPT
SELECT amname AS hidden_am FROM hide_ux_am
ORDER BY 1;

-- show all unhidden access methods
SELECT amname AS unhidden_am FROM no_hide_ux_am
EXCEPT
(
    SELECT amname FROM no_hide_ux_am
    EXCEPT
    SELECT amname FROM hide_ux_am
)
ORDER BY 1;

-- UX_PROC VISIBILITY
-- check if we correctly determine whether a procedure is uxmpp dependent or not.
CREATE TABLE no_hide_ux_proc(proname text);
CREATE TABLE hide_ux_proc(proname text);

-- create a procedure that depends on noderole type which is a uxmpp object
CREATE OR REPLACE PROCEDURE uxmpp_depended_proc(nrole noderole)
LANGUAGE SQL
AS $$
$$;

-- create a procedure that does not depend on uxmpp
CREATE OR REPLACE PROCEDURE uxmpp_independed_proc(id int)
LANGUAGE SQL
AS $$
$$;

-- store all access procedures
SET uxmpp.hide_uxmpp_dependent_objects TO false;
INSERT INTO no_hide_ux_proc SELECT proname FROM ux_proc;

-- store all access procedures except uxmpp procedures
SET uxmpp.hide_uxmpp_dependent_objects TO true;
INSERT INTO hide_ux_proc SELECT proname FROM ux_proc;

-- prove that some procedures are hidden or not
SELECT proname,
       CASE
           WHEN proname IN
           (
               SELECT proname FROM no_hide_ux_proc
               EXCEPT
               SELECT proname FROM hide_ux_proc
           ) THEN true
           ELSE false
       END AS is_hidden
FROM (VALUES ('master_add_node'), ('format'),
('uxmpp_depended_proc'), ('uxmpp_independed_proc')) procs(proname);

-- drop the namespace with all its objects
DROP SCHEMA uxmpp_dependend_object CASCADE;
