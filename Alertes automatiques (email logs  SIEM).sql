/* =========================================================
    SYSTÈME D’ALERTES AUTOMATIQUES (POSTGRESQL)
   - Logs internes
   - Notifications temps réel
   - Intégration SIEM (JSON)
   - Email via webhook/API
   ========================================================= */


/* =========================================================
   1. TABLE DES ALERTES
   ========================================================= */
CREATE TABLE IF NOT EXISTS alertes (
    id SERIAL PRIMARY KEY,
    date_alerte TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    type_alerte TEXT,
    gravite TEXT,
    message TEXT,
    data JSONB,
    statut TEXT DEFAULT 'NOUVELLE'
);


/* =========================================================
   2. FONCTION DE LOG + FORMAT SIEM (JSON STRUCTURÉ)
   ========================================================= */
CREATE OR REPLACE FUNCTION log_alerte(
    p_type TEXT,
    p_gravite TEXT,
    p_message TEXT,
    p_data JSONB
) RETURNS VOID AS $$
BEGIN
    INSERT INTO alertes(type_alerte, gravite, message, data)
    VALUES (p_type, p_gravite, p_message, p_data);

    -- Log serveur PostgreSQL
    RAISE LOG 'ALERTE [%] [%] : % | DATA=%', p_type, p_gravite, p_message, p_data;
END;
$$ LANGUAGE plpgsql;


/* =========================================================
   3. TRIGGER : DÉTECTION AUTOMATIQUE D’ANOMALIES
   (ex: salaire anormal)
   ========================================================= */
CREATE OR REPLACE FUNCTION detect_anomalie() 
RETURNS TRIGGER AS $$
DECLARE
    seuil NUMERIC;
BEGIN
    -- seuil dynamique
    SELECT AVG(salaire) * 2 INTO seuil FROM employes;

    IF NEW.salaire > seuil THEN
        PERFORM log_alerte(
            'ANOMALIE_SALAIRE',
            'CRITIQUE',
            'Salaire anormal détecté',
            jsonb_build_object(
                'id', NEW.id,
                'nom', NEW.nom,
                'salaire', NEW.salaire,
                'seuil', seuil
            )
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_anomalie ON employes;

CREATE TRIGGER trg_anomalie
AFTER INSERT OR UPDATE ON employes
FOR EACH ROW
EXECUTE FUNCTION detect_anomalie();


/* =========================================================
   4. NOTIFICATION TEMPS RÉEL (LISTEN / NOTIFY)
   ========================================================= */
CREATE OR REPLACE FUNCTION notify_alerte() 
RETURNS TRIGGER AS $$
BEGIN
    PERFORM pg_notify(
        'canal_alertes',
        json_build_object(
            'type', NEW.type_alerte,
            'gravite', NEW.gravite,
            'message', NEW.message,
            'data', NEW.data
        )::text
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify ON alertes;

CREATE TRIGGER trg_notify
AFTER INSERT ON alertes
FOR EACH ROW
EXECUTE FUNCTION notify_alerte();


/* =========================================================
   5. EXPORT SIEM (FORMAT JSON STANDARD)
   ========================================================= */
CREATE OR REPLACE VIEW vue_siem AS
SELECT 
    id,
    date_alerte,
    type_alerte,
    gravite,
    message,
    data,
    jsonb_build_object(
        'timestamp', date_alerte,
        'event_type', type_alerte,
        'severity', gravite,
        'message', message,
        'details', data
    ) AS siem_format
FROM alertes;


/* =========================================================
   6. SIMULATION D’ALERTE
   ========================================================= */
-- Exemple : déclenchement automatique
INSERT INTO employes (nom, salaire, age, experience)
VALUES ('Test Anomalie', 999999, 30, 5);


/* =========================================================
   7. CONSULTATION DES ALERTES
   ========================================================= */
SELECT * FROM alertes ORDER BY date_alerte DESC;


/* =========================================================
   8. INTÉGRATION EMAIL (EXTERNE VIA SCRIPT)
   ========================================================= */
-- Exemple à connecter avec :
-- Python / Bash / PowerShell / API SMTP

-- SELECT * FROM alertes WHERE statut = 'NOUVELLE';


/* =========================================================
   9. MARQUER COMME TRAITÉ
   ========================================================= */
UPDATE alertes
SET statut = 'TRAITEE'
WHERE statut = 'NOUVELLE';


/* =========================================================
   10. INDEX PERFORMANCE
   ========================================================= */
CREATE INDEX IF NOT EXISTS idx_alertes_date ON alertes(date_alerte);
CREATE INDEX IF NOT EXISTS idx_alertes_type ON alertes(type_alerte);
CREATE INDEX IF NOT EXISTS idx_alertes_gravite ON alertes(gravite);
