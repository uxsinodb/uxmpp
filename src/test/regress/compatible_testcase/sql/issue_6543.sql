CREATE SCHEMA issue_6543;
SET search_path TO issue_6543;
SET uxmpp.shard_count TO 4;
SET uxmpp.shard_replication_factor TO 1;
SET uxmpp.next_shard_id TO 67322500;

CREATE TABLE event (
  tenant_id varchar,
  id bigint,
  primary key (tenant_id, id)
);

CREATE TABLE page (
  tenant_id varchar,
  id int,
  primary key (tenant_id, id)
);

SELECT CREATE_DISTRIBUTED_TABLE('EVENT', 'TENANT_ID');

SELECT CREATE_DISTRIBUTED_TABLE('PAGE', 'TENANT_ID', colocate_with => 'EVENT');
alter table page add constraint fk21 foreign key (tenant_id, id) references event;

SET client_min_messages TO WARNING;
DROP SCHEMA issue_6543 CASCADE;
