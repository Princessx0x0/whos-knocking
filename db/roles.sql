-- Run this ONCE as the admin user (wkadmin), from the API server, in step 3.
-- Usage: psql "host=<db_endpoint> dbname=guestbook user=wkadmin sslmode=require" \
--          -v app_password='<a long random password>' -f roles.sql

-- The only table the app needs.
CREATE TABLE IF NOT EXISTS entries (
    id         bigserial    PRIMARY KEY,
    name       varchar(80)  NOT NULL,
    message    varchar(500) NOT NULL,
    created_at timestamptz  NOT NULL DEFAULT now()
);

-- The app's own login. Least privilege: it can read and add entries, nothing else.
-- No UPDATE, no DELETE, no DROP, no creating tables. A hijacked API can't wipe the guestbook.
CREATE ROLE guestbook_app LOGIN PASSWORD :'app_password';

REVOKE CONNECT ON DATABASE guestbook FROM PUBLIC;
GRANT  CONNECT ON DATABASE guestbook TO guestbook_app;

GRANT USAGE ON SCHEMA public TO guestbook_app;
GRANT SELECT, INSERT ON entries TO guestbook_app;
GRANT USAGE ON SEQUENCE entries_id_seq TO guestbook_app;
