-- ============================================================
--  KOSONGKAN SEMUA TABEL DI DATABASE APLIKASI ABL
--  Jalankan di phpMyAdmin > SQL tab
-- ============================================================
--
--  CARA PAKAI:
--  1. Buka phpMyAdmin, pilih database mana saja (tidak penting)
--  2. Klik tab "SQL", tempel semua isi file ini, klik "Go"
--
--  CATATAN PENTING:
--  - Tabel tetap ada, hanya datanya yang dihapus (TRUNCATE)
--  - Akun admin ikut terhapus, tapi akan dibuat lagi otomatis
--    saat service auth start ulang (auth/src/main/resources/data.sql)
--  - Tabel yang belum pernah dibuat (misal read_db.order_view)
--    otomatis dilewati, tidak error
-- ============================================================


-- ----------------------------------------------------------------
-- CARA 1 (recommended) - kosongkan per tabel yang sudah pasti ada
-- ----------------------------------------------------------------
-- Ganti blok ini dengan daftar tabel yang SESUNGGUHNYA ada.
-- Cara cek daftar tabel:
--   SELECT table_schema, table_name FROM information_schema.tables
--   WHERE table_schema IN ('auth_db','order_db','produk_db','pelanggan_db','read_db');
--
-- SET FOREIGN_KEY_CHECKS = 0;
-- TRUNCATE TABLE auth_db.users;
-- TRUNCATE TABLE order_db.orders;
-- TRUNCATE TABLE produk_db.produk;
-- TRUNCATE TABLE pelanggan_db.pelanggan;
-- SET FOREIGN_KEY_CHECKS = 1;


-- ----------------------------------------------------------------
-- CARA 2 (paling aman) - otomatis semua tabel di 5 database
-- Tidak error walau ada database/tabel yang belum ada.
-- ----------------------------------------------------------------

SET FOREIGN_KEY_CHECKS = 0;

DROP PROCEDURE IF EXISTS truncate_all_tables;

DELIMITER $$

CREATE PROCEDURE truncate_all_tables(IN nama_db VARCHAR(64))
BEGIN
  DECLARE selesai INT DEFAULT FALSE;
  DECLARE nama_tabel VARCHAR(128);

  DECLARE kursor CURSOR FOR
    SELECT table_name
    FROM information_schema.tables
    WHERE table_schema = nama_db
      AND table_type = 'BASE TABLE';

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET selesai = TRUE;

  OPEN kursor;

  loop_tabel: LOOP
    FETCH kursor INTO nama_tabel;
    IF selesai THEN
      LEAVE loop_tabel;
    END IF;

    SET @sql = CONCAT('TRUNCATE TABLE `', nama_db, '`.`', nama_tabel, '`');
    PREPARE stmt FROM @sql;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
  END LOOP;

  CLOSE kursor;

  SELECT CONCAT('  -> ', nama_db, ' : ', COUNT(*), ' tabel dikosongkan') AS hasil
  FROM information_schema.tables
  WHERE table_schema = nama_db AND table_type = 'BASE TABLE';
END$$

DELIMITER ;


-- Jalankan untuk semua database aplikasi
CALL truncate_all_tables('auth_db');
CALL truncate_all_tables('order_db');
CALL truncate_all_tables('produk_db');
CALL truncate_all_tables('pelanggan_db');
CALL truncate_all_tables('read_db');


DROP PROCEDURE IF EXISTS truncate_all_tables;

SET FOREIGN_KEY_CHECKS = 1;


-- ----------------------------------------------------------------
-- CARA 3 - reset total: hapus database, biar dibuat ulang dari nol
-- Dipakai kalau mau benar-benar bersih, termasuk accounts + tabel
-- ----------------------------------------------------------------
--
-- DROP DATABASE IF EXISTS auth_db;
-- DROP DATABASE IF EXISTS order_db;
-- DROP DATABASE IF EXISTS produk_db;
-- DROP DATABASE IF EXISTS pelanggan_db;
-- DROP DATABASE IF EXISTS read_db;
--
-- Setelah itu, jalankan ulang service auth, produk, pelanggan,
-- order, order-read. Hibernate akan membuat database + tabel
-- otomatis, dan admin akan ter-seed lagi.


-- ----------------------------------------------------------------
-- CARA 4 - reset total tapi pertahankan tabel paling aman
-- Hapus semua baris dengan DELETE (butuh hak delete, bukan drop)
-- Cocok kalau tidak boleh mengubah struktur tabel
-- ----------------------------------------------------------------
--
-- SET FOREIGN_KEY_CHECKS = 0;
-- DELETE FROM auth_db.users;
-- DELETE FROM order_db.orders;
-- SET FOREIGN_KEY_CHECKS = 1;


-- ============================================================
--  CEK HASIL - jalankan ini buat pastikan semuanya kosong
-- ============================================================
SELECT 'auth_db.users' AS tabel, COUNT(*) AS jumlah_baris FROM auth_db.users
UNION ALL SELECT 'order_db.orders', COUNT(*) FROM order_db.orders
UNION ALL SELECT 'pelanggan_db.pelanggan', COUNT(*) FROM pelanggan_db.pelanggan;