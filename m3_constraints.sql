USE gorab;

DROP TRIGGER IF EXISTS cek_trip_baru;
DROP TRIGGER IF EXISTS cek_perubahan_trip;
DROP TRIGGER IF EXISTS cek_rating_baru;
DROP TRIGGER IF EXISTS cek_perubahan_rating;
DROP TRIGGER IF EXISTS cek_pembayaran_baru;
DROP TRIGGER IF EXISTS cek_perubahan_pembayaran;
DROP TRIGGER IF EXISTS cek_evaluasi_baru;
DROP TRIGGER IF EXISTS cek_perubahan_evaluasi;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_trip_baru;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_trip_ubah;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_trip_hapus;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_rating_baru;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_rating_ubah;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_rating_hapus;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_evaluasi_baru;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_evaluasi_ubah;
DROP TRIGGER IF EXISTS refresh_prioritas_setelah_evaluasi_hapus;
DROP PROCEDURE IF EXISTS update_status_driver_prioritas;
DROP VIEW IF EXISTS view_performa_pengemudi;

ALTER TABLE Pengemudi
    ADD COLUMN IF NOT EXISTS is_priority_driver BOOLEAN NOT NULL DEFAULT FALSE;


CREATE VIEW view_performa_pengemudi AS
SELECT
    p.email AS email_pengemudi,
    u.nama_lengkap AS nama_pengemudi,
    ts.jumlah_trip_selesai,
    rs.rata_rata_rating,
    es.persentase_kehadiran_shift
FROM Pengemudi p
JOIN Pengguna u
    ON u.email = p.email
LEFT JOIN (
    SELECT
        pp.email_pengemudi,
        COUNT(*) AS jumlah_trip_selesai
    FROM Trip t
    JOIN PermintaanPerjalanan pp
        ON pp.id_permintaan = t.id_permintaan
    WHERE t.status = 'COMPLETED'
      AND pp.email_pengemudi IS NOT NULL
    GROUP BY pp.email_pengemudi
) ts
    ON ts.email_pengemudi = p.email
LEFT JOIN (
    SELECT
        pp.email_pengemudi,
        AVG(r.skor) AS rata_rata_rating
    FROM Rating r
    JOIN Trip t
        ON t.id_trip = r.id_trip
    JOIN PermintaanPerjalanan pp
        ON pp.id_permintaan = t.id_permintaan
    WHERE t.status = 'COMPLETED'
      AND pp.email_pengemudi IS NOT NULL
    GROUP BY pp.email_pengemudi
) rs
    ON rs.email_pengemudi = p.email
LEFT JOIN (
    SELECT
        email_pengemudi,
        (
            SUM(
                CASE
                    WHEN status_kehadiran = 'hadir'
                    THEN 1
                    ELSE 0
                END
            ) * 100.0 / COUNT(*)
        ) AS persentase_kehadiran_shift
    FROM Evaluasi
    GROUP BY email_pengemudi
) es
    ON es.email_pengemudi = p.email;

DELIMITER //

CREATE PROCEDURE test_priority_driver_john()
BEGIN
    DECLARE i INT DEFAULT 1;

    WHILE i <= 50 DO
        INSERT INTO PermintaanPerjalanan
            (id_permintaan, lokasi_penjemputan, lokasi_tujuan, waktu_permintaan, status, email_penumpang, email_pengemudi)
        VALUES
            (9000 + i,
             'Jl. Dago No. 11, Bandung',
             'Jl. Sudirman No. 12, Jakarta',
             DATE_ADD('2026-05-01 08:00:00', INTERVAL i MINUTE),
             'ACCEPTED',
             'raphaelnugroho@gmail.com',
             'johnf10@gmail.com');

        INSERT INTO Trip
            (id_trip, waktu_mulai, waktu_selesai, status, id_permintaan, id_promo)
        VALUES
            (10000 + i,
             DATE_ADD('2026-05-01 08:10:00', INTERVAL i MINUTE),
             DATE_ADD('2026-05-01 08:35:00', INTERVAL i MINUTE),
             'COMPLETED',
             9000 + i,
             NULL);

        INSERT INTO Rating
            (id_rating, skor, komentar, id_trip)
        VALUES
            (11000 + i,
             5,
             'Buat testing doang bro',
             10000 + i);

        SET i = i + 1;
    END WHILE;
END//

CREATE PROCEDURE update_status_driver_prioritas(IN p_email_driver VARCHAR(50))
BEGIN
    DECLARE jumlah_driver_ditemukan INT DEFAULT 0;
    DECLARE jumlah_trip_selesai_driver INT DEFAULT 0;
    DECLARE rata_rata_rating_driver DECIMAL(10,2) DEFAULT 0;
    DECLARE persentase_kehadiran_shift_driver DECIMAL(10,2) DEFAULT 0;

    IF p_email_driver IS NOT NULL THEN
        SELECT COUNT(*)
        INTO jumlah_driver_ditemukan
        FROM Pengemudi
        WHERE email = p_email_driver;

        IF jumlah_driver_ditemukan > 0 THEN
            SELECT
                jumlah_trip_selesai,
                rata_rata_rating,
                persentase_kehadiran_shift
            INTO
                jumlah_trip_selesai_driver,
                rata_rata_rating_driver,
                persentase_kehadiran_shift_driver
            FROM view_performa_pengemudi
            WHERE email_pengemudi = p_email_driver;

            UPDATE Pengemudi
            SET is_priority_driver = 
                CASE
                    WHEN jumlah_trip_selesai_driver >= 50
                    AND rata_rata_rating_driver >= 4.5
                    AND persentase_kehadiran_shift_driver >= 90
                    THEN TRUE
                    ELSE FALSE
                END
            WHERE email = p_email_driver;
        END IF;
    END IF;
END//


CREATE TRIGGER cek_trip_baru
BEFORE INSERT ON Trip
FOR EACH ROW
BEGIN
    DECLARE jumlah_permintaan INT DEFAULT 0;
    DECLARE status_permintaan VARCHAR(20);
    DECLARE email_driver VARCHAR(50);

    DECLARE permintaan_tidak_ditemukan CONDITION FOR SQLSTATE '45001';
    DECLARE status_tidak_valid CONDITION FOR SQLSTATE '45002';
    DECLARE ongoing_trip_exists CONDITION FOR SQLSTATE '45003';

    DECLARE EXIT HANDLER FOR permintaan_tidak_ditemukan
    BEGIN
        SIGNAL permintaan_tidak_ditemukan
        SET MESSAGE_TEXT = 'Permintaan perjalanan tidak ditemukan';
    END;

    DECLARE EXIT HANDLER FOR status_tidak_valid
    BEGIN
        SIGNAL status_tidak_valid
        SET MESSAGE_TEXT = 'Trip hanya dapat dibuat untuk permintaan berstatus ACCEPTED';
    END;

    DECLARE EXIT HANDLER FOR ongoing_trip_exists
    BEGIN
        SIGNAL ongoing_trip_exists
        SET MESSAGE_TEXT = 'Pengemudi tidak boleh memiliki lebih dari satu trip ONGOING';
    END;

    SELECT COUNT(*), MAX(status), MAX(email_pengemudi)
    INTO jumlah_permintaan, status_permintaan, email_driver
    FROM PermintaanPerjalanan
    WHERE id_permintaan = NEW.id_permintaan;

    IF jumlah_permintaan = 0 THEN
        SIGNAL permintaan_tidak_ditemukan;
    END IF;

    IF status_permintaan <> 'ACCEPTED' THEN
        SIGNAL status_tidak_valid;
    END IF;

    IF NEW.status = 'ONGOING'
       AND email_driver IS NOT NULL
       AND EXISTS (
            SELECT 1
            FROM Trip t
            JOIN PermintaanPerjalanan pp
                ON pp.id_permintaan = t.id_permintaan
            WHERE t.status = 'ONGOING'
              AND pp.email_pengemudi = email_driver
       ) THEN
        SIGNAL ongoing_trip_exists;
    END IF;

END//



CREATE TRIGGER cek_perubahan_trip
BEFORE UPDATE ON Trip
FOR EACH ROW
BEGIN
    DECLARE jumlah_permintaan INT DEFAULT 0;
    DECLARE status_permintaan VARCHAR(20);
    DECLARE email_driver VARCHAR(50);

    DECLARE permintaan_tidak_ditemukan CONDITION FOR SQLSTATE '45001';
    DECLARE status_tidak_valid CONDITION FOR SQLSTATE '45002';
    DECLARE perubahan_completed_tidak_valid CONDITION FOR SQLSTATE '45003';
    DECLARE ongoing_trip_exists CONDITION FOR SQLSTATE '45004';

    DECLARE EXIT HANDLER FOR permintaan_tidak_ditemukan
    BEGIN
        SIGNAL permintaan_tidak_ditemukan
        SET MESSAGE_TEXT = 'Permintaan perjalanan tidak ditemukan';
    END;

    DECLARE EXIT HANDLER FOR status_tidak_valid
    BEGIN
        SIGNAL status_tidak_valid
        SET MESSAGE_TEXT = 'Trip hanya dapat memakai permintaan berstatus ACCEPTED';
    END;

    DECLARE EXIT HANDLER FOR perubahan_completed_tidak_valid
    BEGIN
        SIGNAL perubahan_completed_tidak_valid
        SET MESSAGE_TEXT = 'Trip yang sudah memiliki rating atau pembayaran tidak boleh diubah dari COMPLETED';
    END;

    DECLARE EXIT HANDLER FOR ongoing_trip_exists
    BEGIN
        SIGNAL ongoing_trip_exists
        SET MESSAGE_TEXT = 'Pengemudi tidak boleh memiliki lebih dari satu trip ONGOING';
    END;

    SELECT COUNT(*), MAX(status), MAX(email_pengemudi)
    INTO jumlah_permintaan, status_permintaan, email_driver
    FROM PermintaanPerjalanan
    WHERE id_permintaan = NEW.id_permintaan;

    IF jumlah_permintaan = 0 THEN
        SIGNAL permintaan_tidak_ditemukan;
    END IF;

    IF status_permintaan <> 'ACCEPTED' THEN
        SIGNAL status_tidak_valid;
    END IF;

    IF OLD.status = 'COMPLETED'
       AND NEW.status <> 'COMPLETED'
       AND (
            EXISTS (
                SELECT 1
                FROM Rating r
                WHERE r.id_trip = OLD.id_trip
            )
            OR EXISTS (
                SELECT 1
                FROM Pembayaran p
                WHERE p.id_trip = OLD.id_trip
            )
       ) THEN
        SIGNAL perubahan_completed_tidak_valid;
    END IF;

    IF NEW.status = 'ONGOING'
       AND email_driver IS NOT NULL
       AND EXISTS (
            SELECT 1
            FROM Trip t
            JOIN PermintaanPerjalanan pp
                ON pp.id_permintaan = t.id_permintaan
            WHERE t.status = 'ONGOING'
              AND pp.email_pengemudi = email_driver
              AND t.id_trip <> NEW.id_trip
       ) THEN
        SIGNAL ongoing_trip_exists;
    END IF;

END//

-- Trigger: Rating hanya boleh dibuat untuk Trip COMPLETED.
CREATE TRIGGER cek_rating_baru
BEFORE INSERT ON Rating
FOR EACH ROW
BEGIN
    DECLARE jumlah_trip INT DEFAULT 0;
    DECLARE status_trip VARCHAR(20);

    DECLARE trip_tidak_ditemukan CONDITION FOR SQLSTATE '45001';
    DECLARE status_tidak_valid CONDITION FOR SQLSTATE '45002';

    DECLARE EXIT HANDLER FOR trip_tidak_ditemukan
    BEGIN
        SIGNAL trip_tidak_ditemukan
        SET MESSAGE_TEXT = 'Trip tidak ditemukan';
    END;

    DECLARE EXIT HANDLER FOR status_tidak_valid
    BEGIN
        SIGNAL status_tidak_valid
        SET MESSAGE_TEXT = 'Rating hanya dapat dibuat untuk Trip berstatus COMPLETED';
    END;

    SELECT COUNT(*), MAX(status)
    INTO jumlah_trip, status_trip
    FROM Trip
    WHERE id_trip = NEW.id_trip;

    IF jumlah_trip = 0 THEN
        SIGNAL trip_tidak_ditemukan;
    END IF;

    IF status_trip <> 'COMPLETED' THEN
        SIGNAL status_tidak_valid;
    END IF;
END//

-- Trigger: perubahan Rating tetap harus mengacu ke Trip COMPLETED.
CREATE TRIGGER cek_perubahan_rating
BEFORE UPDATE ON Rating
FOR EACH ROW
BEGIN
    DECLARE jumlah_trip INT DEFAULT 0;
    DECLARE status_trip VARCHAR(20);

    DECLARE trip_tidak_ditemukan CONDITION FOR SQLSTATE '45001';
    DECLARE status_tidak_valid CONDITION FOR SQLSTATE '45002';

    DECLARE EXIT HANDLER FOR trip_tidak_ditemukan
    BEGIN
        SIGNAL trip_tidak_ditemukan
        SET MESSAGE_TEXT = 'Trip tidak ditemukan';
    END;

    DECLARE EXIT HANDLER FOR status_tidak_valid
    BEGIN
        SIGNAL status_tidak_valid
        SET MESSAGE_TEXT = 'Rating hanya dapat mengacu ke Trip berstatus COMPLETED';
    END;

    SELECT COUNT(*), MAX(status)
    INTO jumlah_trip, status_trip
    FROM Trip
    WHERE id_trip = NEW.id_trip;

    IF jumlah_trip = 0 THEN
        SIGNAL trip_tidak_ditemukan;
    END IF;

    IF status_trip <> 'COMPLETED' THEN
        SIGNAL status_tidak_valid;
    END IF;
END//

-- Trigger: Pembayaran hanya boleh dibuat untuk Trip COMPLETED.
CREATE TRIGGER cek_pembayaran_baru
BEFORE INSERT ON Pembayaran
FOR EACH ROW
BEGIN
    DECLARE jumlah_trip INT DEFAULT 0;
    DECLARE status_trip VARCHAR(20);

    DECLARE trip_tidak_ditemukan CONDITION FOR SQLSTATE '45001';
    DECLARE status_tidak_valid CONDITION FOR SQLSTATE '45002';

    DECLARE EXIT HANDLER FOR trip_tidak_ditemukan
    BEGIN
        SIGNAL trip_tidak_ditemukan
        SET MESSAGE_TEXT = 'Trip tidak ditemukan';
    END;

    DECLARE EXIT HANDLER FOR status_tidak_valid
    BEGIN
        SIGNAL status_tidak_valid
        SET MESSAGE_TEXT = 'Pembayaran hanya dapat dibuat untuk Trip berstatus COMPLETED';
    END;

    SELECT COUNT(*), MAX(status)
    INTO jumlah_trip, status_trip
    FROM Trip
    WHERE id_trip = NEW.id_trip;

    IF jumlah_trip = 0 THEN
        SIGNAL trip_tidak_ditemukan;
    END IF;

    IF status_trip <> 'COMPLETED' THEN
        SIGNAL status_tidak_valid;
    END IF;
END//

-- Trigger: perubahan Pembayaran tetap harus mengacu ke Trip COMPLETED.
CREATE TRIGGER cek_perubahan_pembayaran
BEFORE UPDATE ON Pembayaran
FOR EACH ROW
BEGIN
    DECLARE jumlah_trip INT DEFAULT 0;
    DECLARE status_trip VARCHAR(20);

    DECLARE trip_tidak_ditemukan CONDITION FOR SQLSTATE '45001';
    DECLARE status_tidak_valid CONDITION FOR SQLSTATE '45002';

    DECLARE EXIT HANDLER FOR trip_tidak_ditemukan
    BEGIN
        SIGNAL trip_tidak_ditemukan
        SET MESSAGE_TEXT = 'Trip tidak ditemukan';
    END;

    DECLARE EXIT HANDLER FOR status_tidak_valid
    BEGIN
        SIGNAL status_tidak_valid
        SET MESSAGE_TEXT = 'Pembayaran hanya dapat mengacu ke Trip berstatus COMPLETED';
    END;

    SELECT COUNT(*), MAX(status)
    INTO jumlah_trip, status_trip
    FROM Trip
    WHERE id_trip = NEW.id_trip;

    IF jumlah_trip = 0 THEN
        SIGNAL trip_tidak_ditemukan;
    END IF;

    IF status_trip <> 'COMPLETED' THEN
        SIGNAL status_tidak_valid;
    END IF;
END//

-- Trigger: Evaluasi harus konsisten antara status kehadiran, durasi kerja, dan penilaian.
CREATE TRIGGER cek_evaluasi_baru
BEFORE INSERT ON Evaluasi
FOR EACH ROW
BEGIN
    DECLARE evaluasi_tidak_hadir_tidak_valid CONDITION FOR SQLSTATE '45001';
    DECLARE evaluasi_hadir_tidak_valid CONDITION FOR SQLSTATE '45002';
    DECLARE status_kehadiran_tidak_valid CONDITION FOR SQLSTATE '45003';

    DECLARE EXIT HANDLER FOR evaluasi_tidak_hadir_tidak_valid
    BEGIN
        SIGNAL evaluasi_tidak_hadir_tidak_valid
        SET MESSAGE_TEXT = 'Evaluasi tidak hadir harus memiliki durasi_kerja 0 dan penilaian NULL';
    END;

    DECLARE EXIT HANDLER FOR evaluasi_hadir_tidak_valid
    BEGIN
        SIGNAL evaluasi_hadir_tidak_valid
        SET MESSAGE_TEXT = 'Evaluasi hadir harus memiliki durasi_kerja > 0 dan penilaian tidak NULL';
    END;

    DECLARE EXIT HANDLER FOR status_kehadiran_tidak_valid
    BEGIN
        SIGNAL status_kehadiran_tidak_valid
        SET MESSAGE_TEXT = 'status_kehadiran harus bernilai hadir atau tidak hadir';
    END;

    IF NEW.status_kehadiran = 'tidak hadir' THEN
        IF NEW.durasi_kerja <> 0 OR NEW.penilaian IS NOT NULL THEN
            SIGNAL evaluasi_tidak_hadir_tidak_valid;
        END IF;
    ELSEIF NEW.status_kehadiran = 'hadir' THEN
        IF NEW.durasi_kerja <= 0 OR NEW.penilaian IS NULL THEN
            SIGNAL evaluasi_hadir_tidak_valid;
        END IF;
    ELSE
        SIGNAL status_kehadiran_tidak_valid;
    END IF;
END//

-- Trigger: perubahan Evaluasi harus konsisten antara status kehadiran, durasi kerja, dan penilaian.
CREATE TRIGGER cek_perubahan_evaluasi
BEFORE UPDATE ON Evaluasi
FOR EACH ROW
BEGIN
    DECLARE evaluasi_tidak_hadir_tidak_valid CONDITION FOR SQLSTATE '45001';
    DECLARE evaluasi_hadir_tidak_valid CONDITION FOR SQLSTATE '45002';
    DECLARE status_kehadiran_tidak_valid CONDITION FOR SQLSTATE '45003';

    DECLARE EXIT HANDLER FOR evaluasi_tidak_hadir_tidak_valid
    BEGIN
        SIGNAL evaluasi_tidak_hadir_tidak_valid
        SET MESSAGE_TEXT = 'Evaluasi tidak hadir harus memiliki durasi_kerja 0 dan penilaian NULL';
    END;

    DECLARE EXIT HANDLER FOR evaluasi_hadir_tidak_valid
    BEGIN
        SIGNAL evaluasi_hadir_tidak_valid
        SET MESSAGE_TEXT = 'Evaluasi hadir harus memiliki durasi_kerja > 0 dan penilaian tidak NULL';
    END;

    DECLARE EXIT HANDLER FOR status_kehadiran_tidak_valid
    BEGIN
        SIGNAL status_kehadiran_tidak_valid
        SET MESSAGE_TEXT = 'status_kehadiran harus bernilai hadir atau tidak hadir';
    END;

    IF NEW.status_kehadiran = 'tidak hadir' THEN
        IF NEW.durasi_kerja <> 0 OR NEW.penilaian IS NOT NULL THEN
            SIGNAL evaluasi_tidak_hadir_tidak_valid;
        END IF;
    ELSEIF NEW.status_kehadiran = 'hadir' THEN
        IF NEW.durasi_kerja <= 0 OR NEW.penilaian IS NULL THEN
            SIGNAL evaluasi_hadir_tidak_valid;
        END IF;
    ELSE
        SIGNAL status_kehadiran_tidak_valid;
    END IF;
END//

-- Trigger: setelah Trip dibuat, status priority pengemudi terkait diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_trip_baru
AFTER INSERT ON Trip
FOR EACH ROW
BEGIN
    DECLARE email_driver VARCHAR(50);

    SELECT email_pengemudi
    INTO email_driver
    FROM PermintaanPerjalanan
    WHERE id_permintaan = NEW.id_permintaan;

    CALL update_status_driver_prioritas(email_driver);
END//

-- Trigger: setelah Trip berubah, status priority pengemudi lama dan baru diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_trip_ubah
AFTER UPDATE ON Trip
FOR EACH ROW
BEGIN
    DECLARE email_driver_lama VARCHAR(50);
    DECLARE email_driver_baru VARCHAR(50);

    SELECT email_pengemudi
    INTO email_driver_lama
    FROM PermintaanPerjalanan
    WHERE id_permintaan = OLD.id_permintaan;

    SELECT email_pengemudi
    INTO email_driver_baru
    FROM PermintaanPerjalanan
    WHERE id_permintaan = NEW.id_permintaan;

    CALL update_status_driver_prioritas(email_driver_lama);

    IF email_driver_baru IS NULL
       OR email_driver_lama IS NULL
       OR email_driver_baru <> email_driver_lama THEN
        CALL update_status_driver_prioritas(email_driver_baru);
    END IF;
END//

-- Trigger: setelah Trip dihapus, status priority pengemudi terkait diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_trip_hapus
AFTER DELETE ON Trip
FOR EACH ROW
BEGIN
    DECLARE email_driver VARCHAR(50);

    SELECT email_pengemudi
    INTO email_driver
    FROM PermintaanPerjalanan
    WHERE id_permintaan = OLD.id_permintaan;

    CALL update_status_driver_prioritas(email_driver);
END//

-- Trigger: setelah Rating dibuat, status priority pengemudi terkait diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_rating_baru
AFTER INSERT ON Rating
FOR EACH ROW
BEGIN
    DECLARE email_driver VARCHAR(50);

    SELECT pp.email_pengemudi
    INTO email_driver
    FROM Trip t
    JOIN PermintaanPerjalanan pp
        ON pp.id_permintaan = t.id_permintaan
    WHERE t.id_trip = NEW.id_trip;

    CALL update_status_driver_prioritas(email_driver);
END//

-- Trigger: setelah Rating berubah, status priority pengemudi lama dan baru diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_rating_ubah
AFTER UPDATE ON Rating
FOR EACH ROW
BEGIN
    DECLARE email_driver_lama VARCHAR(50);
    DECLARE email_driver_baru VARCHAR(50);

    SELECT pp.email_pengemudi
    INTO email_driver_lama
    FROM Trip t
    JOIN PermintaanPerjalanan pp
        ON pp.id_permintaan = t.id_permintaan
    WHERE t.id_trip = OLD.id_trip;

    SELECT pp.email_pengemudi
    INTO email_driver_baru
    FROM Trip t
    JOIN PermintaanPerjalanan pp
        ON pp.id_permintaan = t.id_permintaan
    WHERE t.id_trip = NEW.id_trip;

    CALL update_status_driver_prioritas(email_driver_lama);

    IF email_driver_baru IS NULL
       OR email_driver_lama IS NULL
       OR email_driver_baru <> email_driver_lama THEN
        CALL update_status_driver_prioritas(email_driver_baru);
    END IF;
END//

-- Trigger: setelah Rating dihapus, status priority pengemudi terkait diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_rating_hapus
AFTER DELETE ON Rating
FOR EACH ROW
BEGIN
    DECLARE email_driver VARCHAR(50);

    SELECT MAX(pp.email_pengemudi)
    INTO email_driver
    FROM Trip t
    JOIN PermintaanPerjalanan pp
        ON pp.id_permintaan = t.id_permintaan
    WHERE t.id_trip = OLD.id_trip;

    CALL update_status_driver_prioritas(email_driver);
END//

-- Trigger: setelah Evaluasi dibuat, status priority pengemudi terkait diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_evaluasi_baru
AFTER INSERT ON Evaluasi
FOR EACH ROW
BEGIN
    CALL update_status_driver_prioritas(NEW.email_pengemudi);
END//

-- Trigger: setelah Evaluasi berubah, status priority pengemudi lama dan baru diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_evaluasi_ubah
AFTER UPDATE ON Evaluasi
FOR EACH ROW
BEGIN
    CALL update_status_driver_prioritas(OLD.email_pengemudi);

    IF NEW.email_pengemudi <> OLD.email_pengemudi THEN
        CALL update_status_driver_prioritas(NEW.email_pengemudi);
    END IF;
END//

-- Trigger: setelah Evaluasi dihapus, status priority pengemudi terkait diperbarui.
CREATE TRIGGER refresh_prioritas_setelah_evaluasi_hapus
AFTER DELETE ON Evaluasi
FOR EACH ROW
BEGIN
    CALL update_status_driver_prioritas(OLD.email_pengemudi);
END//

DELIMITER ;
