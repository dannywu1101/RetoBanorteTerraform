-- Tabla del simulacro de DR con carga (docs/runbooks/simulacro-dr-con-carga.md).
--
-- Se crea UNA vez en la primaria, antes de encender el escritor, con un rol
-- que pueda crear tablas en la base "app". El usuario IAM de la aplicación NO
-- puede (no recibe roles de base de datos y, desde PostgreSQL 15, PUBLIC ya no
-- tiene CREATE en el esquema public): ver "Bloqueo 3" del runbook.
--
-- La réplica la recibe por replicación: no se crea en us-east4.

CREATE TABLE IF NOT EXISTS drill_writes (
    -- Quién escribió (p. ej. usc1, use4). Con seq forma la llave: dos
    -- escritores o un reinicio nunca chocan.
    writer    text        NOT NULL CHECK (writer ~ '^[a-z0-9-]{1,32}$'),
    -- Número consecutivo por escritor, sin huecos: un hueco en la réplica es
    -- una fila perdida.
    seq       bigint      NOT NULL CHECK (seq > 0),
    -- Hora del cliente al generar la fila (la que se usa para el RPO en s).
    client_ts timestamptz NOT NULL,
    region    text        NOT NULL,
    -- Hora del servidor al insertar (para comparar relojes).
    server_ts timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (writer, seq)
);

-- El usuario IAM de la aplicación solo escribe y lee esta tabla. Sustituir
-- APP_DB_USER por el correo de la cuenta sin ".gserviceaccount.com".
-- GRANT SELECT, INSERT ON drill_writes TO "APP_DB_USER";
