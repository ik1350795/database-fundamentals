-- Library Management System (library_lab) — MySQL 8.0+ / InnoDB
-- Fictional planning case: Eastland Academic Library Network (EALN).
--
-- SAFETY: This script creates and writes only to the new schema
-- `library_lab_demo`. It does NOT drop, overwrite, or modify a pre-existing
-- schema named `library_lab`. Demo rows use reserved example.invalid emails.
--
-- SCALE NOTE: The design target described in the report is a fictional network
-- of 18 member institutions, 72 branches, 1.2 million member accounts, 3.5
-- million catalog titles, 8 million physical copies, and roughly 20 million
-- physical loans per year. These are planning assumptions, not live statistics.
-- The included fixture has 20,000 deterministic loan-history rows for query-plan
-- exercises; it is not a capacity benchmark and does not represent real patrons.

CREATE DATABASE IF NOT EXISTS library_lab_demo
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE library_lab_demo;

SET NAMES utf8mb4;
SET SESSION sql_mode = CONCAT(@@sql_mode, ',STRICT_TRANS_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION');

CREATE TABLE IF NOT EXISTS institution (
  institution_id INT UNSIGNED NOT NULL,
  institution_code VARCHAR(20) NOT NULL,
  institution_name VARCHAR(120) NOT NULL,
  institution_type VARCHAR(30) NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (institution_id),
  UNIQUE KEY uq_institution_code (institution_code),
  CONSTRAINT chk_institution_type CHECK (institution_type IN ('UNIVERSITY','PUBLIC_LIBRARY_SYSTEM'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS branch_library (
  branch_id INT UNSIGNED NOT NULL,
  institution_id INT UNSIGNED NOT NULL,
  branch_code VARCHAR(30) NOT NULL,
  branch_name VARCHAR(120) NOT NULL,
  city VARCHAR(80) NOT NULL,
  province VARCHAR(80) NOT NULL,
  branch_kind VARCHAR(30) NOT NULL,
  opened_on DATE NULL,
  PRIMARY KEY (branch_id),
  UNIQUE KEY uq_branch_institution_code (institution_id, branch_code),
  UNIQUE KEY uq_branch_institution_id (institution_id, branch_id),
  KEY idx_branch_city (city, institution_id),
  CONSTRAINT fk_branch_institution FOREIGN KEY (institution_id)
    REFERENCES institution (institution_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_branch_kind CHECK (branch_kind IN ('CENTRAL','CAMPUS','SUBJECT','PUBLIC'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS staff_member (
  staff_id BIGINT UNSIGNED NOT NULL,
  branch_id INT UNSIGNED NOT NULL,
  staff_code VARCHAR(30) NOT NULL,
  display_name VARCHAR(100) NOT NULL,
  role_name VARCHAR(40) NOT NULL,
  employment_status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
  PRIMARY KEY (staff_id),
  UNIQUE KEY uq_staff_branch_code (branch_id, staff_code),
  KEY idx_staff_branch_status (branch_id, employment_status),
  CONSTRAINT fk_staff_branch FOREIGN KEY (branch_id)
    REFERENCES branch_library (branch_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_staff_status CHECK (employment_status IN ('ACTIVE','INACTIVE'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS patron (
  member_id BIGINT UNSIGNED NOT NULL,
  home_institution_id INT UNSIGNED NOT NULL,
  home_branch_id INT UNSIGNED NOT NULL,
  card_number VARCHAR(30) NOT NULL,
  full_name VARCHAR(100) NOT NULL,
  email VARCHAR(254) NULL,
  phone VARCHAR(30) NULL,
  membership_type VARCHAR(30) NOT NULL,
  member_status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
  joined_on DATE NOT NULL,
  expires_on DATE NULL,
  PRIMARY KEY (member_id),
  UNIQUE KEY uq_patron_card (home_institution_id, card_number),
  UNIQUE KEY uq_patron_email (email),
  KEY idx_patron_home_status (home_institution_id, member_status),
  KEY idx_patron_branch (home_branch_id),
  CONSTRAINT fk_patron_institution FOREIGN KEY (home_institution_id)
    REFERENCES institution (institution_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_patron_home_branch FOREIGN KEY (home_institution_id, home_branch_id)
    REFERENCES branch_library (institution_id, branch_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_patron_type CHECK (membership_type IN ('STUDENT','FACULTY','PUBLIC','VISITING')),
  CONSTRAINT chk_patron_status CHECK (member_status IN ('ACTIVE','SUSPENDED','EXPIRED')),
  CONSTRAINT chk_patron_dates CHECK (expires_on IS NULL OR expires_on >= joined_on)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS publisher (
  publisher_id INT UNSIGNED NOT NULL,
  publisher_name VARCHAR(160) NOT NULL,
  country_code CHAR(2) NULL,
  PRIMARY KEY (publisher_id),
  UNIQUE KEY uq_publisher_name (publisher_name)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS author (
  author_id INT UNSIGNED NOT NULL,
  display_name VARCHAR(160) NOT NULL,
  authority_key VARCHAR(40) NULL,
  PRIMARY KEY (author_id),
  UNIQUE KEY uq_author_authority (authority_key)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS subject_term (
  subject_id INT UNSIGNED NOT NULL,
  subject_code VARCHAR(30) NOT NULL,
  preferred_label VARCHAR(120) NOT NULL,
  PRIMARY KEY (subject_id),
  UNIQUE KEY uq_subject_code (subject_code),
  UNIQUE KEY uq_subject_label (preferred_label)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS book_title (
  title_id BIGINT UNSIGNED NOT NULL,
  isbn13 CHAR(13) NULL,
  title VARCHAR(300) NOT NULL,
  subtitle VARCHAR(300) NULL,
  publisher_id INT UNSIGNED NULL,
  edition_label VARCHAR(60) NULL,
  language_code CHAR(3) NOT NULL DEFAULT 'eng',
  publication_year SMALLINT UNSIGNED NULL,
  material_type VARCHAR(25) NOT NULL DEFAULT 'BOOK',
  catalog_status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
  PRIMARY KEY (title_id),
  UNIQUE KEY uq_title_isbn13 (isbn13),
  KEY idx_title_prefix (title(100)),
  KEY idx_title_publisher_year (publisher_id, publication_year),
  KEY idx_title_type_status (material_type, catalog_status),
  CONSTRAINT fk_title_publisher FOREIGN KEY (publisher_id)
    REFERENCES publisher (publisher_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_title_material CHECK (material_type IN ('BOOK','JOURNAL','MEDIA','REFERENCE')),
  CONSTRAINT chk_title_status CHECK (catalog_status IN ('ACTIVE','WITHDRAWN','UNDER_REVIEW')),
  CONSTRAINT chk_title_year CHECK (publication_year IS NULL OR publication_year BETWEEN 1450 AND 2100)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS title_author (
  title_id BIGINT UNSIGNED NOT NULL,
  author_id INT UNSIGNED NOT NULL,
  author_order TINYINT UNSIGNED NOT NULL DEFAULT 1,
  contribution_role VARCHAR(30) NOT NULL DEFAULT 'AUTHOR',
  PRIMARY KEY (title_id, author_id),
  UNIQUE KEY uq_title_author_order (title_id, author_order),
  KEY idx_title_author_author (author_id, title_id),
  CONSTRAINT fk_title_author_title FOREIGN KEY (title_id)
    REFERENCES book_title (title_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_title_author_author FOREIGN KEY (author_id)
    REFERENCES author (author_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_author_order CHECK (author_order > 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS title_subject (
  title_id BIGINT UNSIGNED NOT NULL,
  subject_id INT UNSIGNED NOT NULL,
  PRIMARY KEY (title_id, subject_id),
  KEY idx_title_subject_subject (subject_id, title_id),
  CONSTRAINT fk_title_subject_title FOREIGN KEY (title_id)
    REFERENCES book_title (title_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_title_subject_subject FOREIGN KEY (subject_id)
    REFERENCES subject_term (subject_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS physical_copy (
  copy_id BIGINT UNSIGNED NOT NULL,
  title_id BIGINT UNSIGNED NOT NULL,
  branch_id INT UNSIGNED NOT NULL,
  barcode VARCHAR(40) NOT NULL,
  call_number VARCHAR(80) NULL,
  shelf_location VARCHAR(80) NULL,
  acquired_on DATE NULL,
  item_status VARCHAR(20) NOT NULL DEFAULT 'AVAILABLE',
  PRIMARY KEY (copy_id),
  UNIQUE KEY uq_copy_barcode (barcode),
  KEY idx_copy_branch_status_title (branch_id, item_status, title_id),
  KEY idx_copy_title_status_branch (title_id, item_status, branch_id),
  CONSTRAINT fk_copy_title FOREIGN KEY (title_id)
    REFERENCES book_title (title_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_copy_branch FOREIGN KEY (branch_id)
    REFERENCES branch_library (branch_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_copy_status CHECK (item_status IN ('AVAILABLE','ON_LOAN','IN_REPAIR','LOST','WITHDRAWN'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS loan (
  loan_id BIGINT UNSIGNED NOT NULL,
  copy_id BIGINT UNSIGNED NOT NULL,
  member_id BIGINT UNSIGNED NOT NULL,
  checkout_branch_id INT UNSIGNED NOT NULL,
  checkout_at DATETIME NOT NULL,
  due_at DATETIME NOT NULL,
  returned_at DATETIME NULL,
  renewal_count TINYINT UNSIGNED NOT NULL DEFAULT 0,
  loan_status VARCHAR(20) NOT NULL DEFAULT 'OPEN',
  PRIMARY KEY (loan_id),
  KEY idx_loan_member_return_due (member_id, returned_at, due_at),
  KEY idx_loan_copy_checkout (copy_id, checkout_at),
  KEY idx_loan_branch_checkout (checkout_branch_id, checkout_at),
  KEY idx_loan_due_status (due_at, loan_status),
  CONSTRAINT fk_loan_copy FOREIGN KEY (copy_id)
    REFERENCES physical_copy (copy_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_loan_member FOREIGN KEY (member_id)
    REFERENCES patron (member_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_loan_branch FOREIGN KEY (checkout_branch_id)
    REFERENCES branch_library (branch_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_loan_dates CHECK (due_at > checkout_at AND (returned_at IS NULL OR returned_at >= checkout_at)),
  CONSTRAINT chk_loan_renewals CHECK (renewal_count <= 20),
  CONSTRAINT chk_loan_status CHECK (loan_status IN ('OPEN','RETURNED','LOST','CANCELLED'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS hold_request (
  hold_id BIGINT UNSIGNED NOT NULL,
  title_id BIGINT UNSIGNED NOT NULL,
  member_id BIGINT UNSIGNED NOT NULL,
  pickup_branch_id INT UNSIGNED NOT NULL,
  placed_at DATETIME NOT NULL,
  expires_at DATETIME NULL,
  queue_position INT UNSIGNED NULL,
  hold_status VARCHAR(20) NOT NULL DEFAULT 'QUEUED',
  PRIMARY KEY (hold_id),
  KEY idx_hold_title_queue (title_id, hold_status, placed_at),
  KEY idx_hold_member_status (member_id, hold_status, placed_at),
  KEY idx_hold_pickup_status (pickup_branch_id, hold_status),
  CONSTRAINT fk_hold_title FOREIGN KEY (title_id)
    REFERENCES book_title (title_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_hold_member FOREIGN KEY (member_id)
    REFERENCES patron (member_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_hold_branch FOREIGN KEY (pickup_branch_id)
    REFERENCES branch_library (branch_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_hold_status CHECK (hold_status IN ('QUEUED','READY','FULFILLED','CANCELLED','EXPIRED'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS fine (
  fine_id BIGINT UNSIGNED NOT NULL,
  loan_id BIGINT UNSIGNED NOT NULL,
  member_id BIGINT UNSIGNED NOT NULL,
  assessed_at DATETIME NOT NULL,
  amount DECIMAL(10,2) NOT NULL,
  currency CHAR(3) NOT NULL DEFAULT 'CNY',
  fine_status VARCHAR(20) NOT NULL DEFAULT 'OPEN',
  PRIMARY KEY (fine_id),
  UNIQUE KEY uq_fine_loan (loan_id),
  KEY idx_fine_member_status_date (member_id, fine_status, assessed_at),
  CONSTRAINT fk_fine_loan FOREIGN KEY (loan_id)
    REFERENCES loan (loan_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_fine_member FOREIGN KEY (member_id)
    REFERENCES patron (member_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_fine_amount CHECK (amount >= 0),
  CONSTRAINT chk_fine_status CHECK (fine_status IN ('OPEN','PART_PAID','PAID','WAIVED'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS fine_payment (
  payment_id BIGINT UNSIGNED NOT NULL,
  fine_id BIGINT UNSIGNED NOT NULL,
  paid_at DATETIME NOT NULL,
  amount DECIMAL(10,2) NOT NULL,
  payment_method VARCHAR(20) NOT NULL,
  receipt_code VARCHAR(40) NOT NULL,
  PRIMARY KEY (payment_id),
  UNIQUE KEY uq_payment_receipt (receipt_code),
  KEY idx_payment_fine_date (fine_id, paid_at),
  CONSTRAINT fk_payment_fine FOREIGN KEY (fine_id)
    REFERENCES fine (fine_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_payment_amount CHECK (amount > 0),
  CONSTRAINT chk_payment_method CHECK (payment_method IN ('CASH','CARD','ONLINE','WAIVER'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS digital_item (
  digital_item_id BIGINT UNSIGNED NOT NULL,
  title_id BIGINT UNSIGNED NOT NULL,
  provider_name VARCHAR(120) NOT NULL,
  provider_asset_key VARCHAR(100) NOT NULL,
  license_model VARCHAR(25) NOT NULL,
  max_concurrent_users INT UNSIGNED NULL,
  license_expires_on DATE NULL,
  access_status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
  PRIMARY KEY (digital_item_id),
  UNIQUE KEY uq_digital_provider_asset (provider_name, provider_asset_key),
  KEY idx_digital_title_status (title_id, access_status),
  CONSTRAINT fk_digital_title FOREIGN KEY (title_id)
    REFERENCES book_title (title_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_digital_license CHECK (license_model IN ('SUBSCRIPTION','SINGLE_USER','CONCURRENT_USER','OPEN_ACCESS')),
  CONSTRAINT chk_digital_status CHECK (access_status IN ('ACTIVE','SUSPENDED','EXPIRED'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS digital_checkout (
  digital_checkout_id BIGINT UNSIGNED NOT NULL,
  digital_item_id BIGINT UNSIGNED NOT NULL,
  member_id BIGINT UNSIGNED NOT NULL,
  session_started_at DATETIME NOT NULL,
  session_ended_at DATETIME NULL,
  session_status VARCHAR(20) NOT NULL DEFAULT 'OPEN',
  PRIMARY KEY (digital_checkout_id),
  KEY idx_digital_member_start (member_id, session_started_at),
  KEY idx_digital_item_start (digital_item_id, session_started_at),
  CONSTRAINT fk_digital_checkout_item FOREIGN KEY (digital_item_id)
    REFERENCES digital_item (digital_item_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_digital_checkout_member FOREIGN KEY (member_id)
    REFERENCES patron (member_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT chk_digital_session CHECK (session_status IN ('OPEN','CLOSED','REVOKED'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS audit_log (
  audit_id BIGINT UNSIGNED NOT NULL,
  actor_type VARCHAR(20) NOT NULL,
  actor_id BIGINT UNSIGNED NULL,
  action_name VARCHAR(60) NOT NULL,
  object_type VARCHAR(40) NOT NULL,
  object_id BIGINT UNSIGNED NULL,
  occurred_at DATETIME NOT NULL,
  request_id VARCHAR(64) NULL,
  PRIMARY KEY (audit_id),
  KEY idx_audit_object_time (object_type, object_id, occurred_at),
  KEY idx_audit_actor_time (actor_type, actor_id, occurred_at),
  CONSTRAINT chk_audit_actor_type CHECK (actor_type IN ('STAFF','PATRON','SERVICE','ADMIN'))
) ENGINE=InnoDB;

-- 18 fictional consortium members: 12 university libraries and 6 public systems.
INSERT IGNORE INTO institution (institution_id, institution_code, institution_name, institution_type) VALUES
(1,'EALN-U01','EALN Member University 01','UNIVERSITY'),
(2,'EALN-U02','EALN Member University 02','UNIVERSITY'),
(3,'EALN-U03','EALN Member University 03','UNIVERSITY'),
(4,'EALN-U04','EALN Member University 04','UNIVERSITY'),
(5,'EALN-U05','EALN Member University 05','UNIVERSITY'),
(6,'EALN-U06','EALN Member University 06','UNIVERSITY'),
(7,'EALN-U07','EALN Member University 07','UNIVERSITY'),
(8,'EALN-U08','EALN Member University 08','UNIVERSITY'),
(9,'EALN-U09','EALN Member University 09','UNIVERSITY'),
(10,'EALN-U10','EALN Member University 10','UNIVERSITY'),
(11,'EALN-U11','EALN Member University 11','UNIVERSITY'),
(12,'EALN-U12','EALN Member University 12','UNIVERSITY'),
(13,'EALN-P01','EALN Public Library System 01','PUBLIC_LIBRARY_SYSTEM'),
(14,'EALN-P02','EALN Public Library System 02','PUBLIC_LIBRARY_SYSTEM'),
(15,'EALN-P03','EALN Public Library System 03','PUBLIC_LIBRARY_SYSTEM'),
(16,'EALN-P04','EALN Public Library System 04','PUBLIC_LIBRARY_SYSTEM'),
(17,'EALN-P05','EALN Public Library System 05','PUBLIC_LIBRARY_SYSTEM'),
(18,'EALN-P06','EALN Public Library System 06','PUBLIC_LIBRARY_SYSTEM');

-- Four branches for each institution produce a 72-branch design footprint.
INSERT IGNORE INTO branch_library (branch_id, institution_id, branch_code, branch_name, city, province, branch_kind, opened_on)
SELECT i.institution_id * 100 + b.branch_no,
       i.institution_id,
       CONCAT(i.institution_code, '-B', LPAD(b.branch_no,2,'0')),
       CASE b.branch_no WHEN 1 THEN 'Central Library' WHEN 2 THEN 'North Campus Library'
            WHEN 3 THEN 'Science and Technology Library' ELSE 'Humanities Library' END,
       CASE MOD(i.institution_id,6) WHEN 0 THEN 'Nanjing' WHEN 1 THEN 'Suzhou'
            WHEN 2 THEN 'Wuxi' WHEN 3 THEN 'Changzhou' WHEN 4 THEN 'Yangzhou' ELSE 'Xuzhou' END,
       'Jiangsu',
       CASE WHEN i.institution_type = 'PUBLIC_LIBRARY_SYSTEM' THEN 'PUBLIC'
            WHEN b.branch_no = 1 THEN 'CENTRAL'
            WHEN b.branch_no = 3 THEN 'SUBJECT' ELSE 'CAMPUS' END,
       DATE_ADD('2000-01-01', INTERVAL (i.institution_id * 90 + b.branch_no) DAY)
FROM institution AS i
CROSS JOIN (SELECT 1 AS branch_no UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4) AS b;

INSERT IGNORE INTO publisher (publisher_id, publisher_name, country_code) VALUES
(301,'EALN Demo Academic Press 01','CN'),(302,'EALN Demo Academic Press 02','CN'),
(303,'EALN Demo Academic Press 03','CN'),(304,'EALN Demo Academic Press 04','CN'),
(305,'EALN Demo Academic Press 05','CN'),(306,'EALN Demo Academic Press 06','CN'),
(307,'EALN Demo Academic Press 07','CN'),(308,'EALN Demo Academic Press 08','CN');

INSERT IGNORE INTO author (author_id, display_name, authority_key) VALUES
(401,'Demo Author 01',NULL),(402,'Demo Author 02',NULL),(403,'Demo Author 03',NULL),(404,'Demo Author 04',NULL),
(405,'Demo Author 05',NULL),(406,'Demo Author 06',NULL),(407,'Demo Author 07',NULL),(408,'Demo Author 08',NULL),
(409,'Demo Author 09',NULL),(410,'Demo Author 10',NULL),(411,'Demo Author 11',NULL),(412,'Demo Author 12',NULL);

INSERT IGNORE INTO subject_term (subject_id, subject_code, preferred_label) VALUES
(501,'DB','Database Systems'),(502,'CS','Computer Science'),(503,'AI','Artificial Intelligence'),
(504,'LIB','Library and Information Science'),(505,'MATH','Mathematics'),(506,'HIST','History'),
(507,'LIT','Literature'),(508,'ENG','Engineering');

-- 24 clearly synthetic catalog titles for a compact but relationally complete fixture.
INSERT IGNORE INTO book_title (title_id, isbn13, title, subtitle, publisher_id, edition_label, language_code, publication_year, material_type, catalog_status)
SELECT 1000 + n,
       CONCAT('9780000000', LPAD(n,3,'0')),
       CONCAT('Demo Catalog Title ', LPAD(n,3,'0')),
       CONCAT('A synthetic course-fixture record ', LPAD(n,3,'0')),
       301 + MOD(n - 1, 8),
       CONCAT('Edition ', 1 + MOD(n - 1, 4)),
       CASE MOD(n,3) WHEN 0 THEN 'eng' WHEN 1 THEN 'zho' ELSE 'eng' END,
       2000 + MOD(n,25),
       CASE WHEN MOD(n,12) = 0 THEN 'JOURNAL' WHEN MOD(n,10) = 0 THEN 'REFERENCE' ELSE 'BOOK' END,
       'ACTIVE'
FROM (
  SELECT 10 * a.d + b.d AS n
  FROM (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2) a
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
) AS seq
WHERE n BETWEEN 1 AND 24;

INSERT IGNORE INTO title_author (title_id, author_id, author_order, contribution_role)
SELECT 1000 + n, 401 + MOD(n - 1, 12), 1, 'AUTHOR'
FROM (
  SELECT 10 * a.d + b.d AS n
  FROM (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2) a
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
) seq WHERE n BETWEEN 1 AND 24;

INSERT IGNORE INTO title_subject (title_id, subject_id)
SELECT 1000 + n, 501 + MOD(n - 1, 8)
FROM (
  SELECT 10 * a.d + b.d AS n
  FROM (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2) a
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
) seq WHERE n BETWEEN 1 AND 24;

-- 120 synthetic physical items distributed over the 72 branches.
INSERT IGNORE INTO physical_copy (copy_id, title_id, branch_id, barcode, call_number, shelf_location, acquired_on, item_status)
SELECT 50000 + n,
       1001 + MOD(n - 1, 24),
       (MOD(n - 1, 18) + 1) * 100 + (MOD(FLOOR((n - 1) / 18), 4) + 1),
       CONCAT('EALN-DEMO-', LPAD(n,8,'0')),
       CONCAT('QA', LPAD(1 + MOD(n - 1,24),4,'0')),
       CONCAT('S', 1 + MOD(n,12), '-R', 1 + MOD(n,8)),
       DATE_ADD('2018-01-01', INTERVAL n DAY),
       CASE WHEN n <= 24 THEN 'ON_LOAN' WHEN MOD(n,37) = 0 THEN 'IN_REPAIR' ELSE 'AVAILABLE' END
FROM (
  SELECT 1000*a.d + 100*b.d + 10*c.d + d.d AS n
  FROM (SELECT 0 d UNION ALL SELECT 1) a
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1) b
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) c
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) d
) seq WHERE n BETWEEN 1 AND 120;

-- Synthetic demonstration members; no real names, emails, or phone numbers.
INSERT IGNORE INTO patron (member_id, home_institution_id, home_branch_id, card_number, full_name, email, phone, membership_type, member_status, joined_on, expires_on)
SELECT 10000 + n,
       MOD(n - 1, 18) + 1,
       (MOD(n - 1, 18) + 1) * 100 + (MOD(FLOOR((n - 1) / 18), 4) + 1),
       CONCAT('DEMO-', LPAD(n,7,'0')),
       CONCAT('Demo Patron ', LPAD(n,3,'0')),
       CONCAT('patron', LPAD(n,4,'0'), '@example.invalid'),
       NULL,
       CASE MOD(n,4) WHEN 0 THEN 'FACULTY' WHEN 1 THEN 'STUDENT' WHEN 2 THEN 'PUBLIC' ELSE 'VISITING' END,
       'ACTIVE', DATE_ADD('2024-01-01', INTERVAL n DAY), NULL
FROM (
  SELECT 10*a.d + b.d AS n
  FROM (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2) a
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
) seq WHERE n BETWEEN 1 AND 24;

INSERT IGNORE INTO staff_member (staff_id, branch_id, staff_code, display_name, role_name, employment_status) VALUES
(2001,101,'DEMO-STF-01','Demo Librarian 01','CIRCULATION','ACTIVE'),
(2002,102,'DEMO-STF-02','Demo Librarian 02','CIRCULATION','ACTIVE'),
(2003,201,'DEMO-STF-03','Demo Librarian 03','CATALOGUING','ACTIVE'),
(2004,301,'DEMO-STF-04','Demo Librarian 04','SYSTEM_ADMIN','ACTIVE'),
(2005,401,'DEMO-STF-05','Demo Librarian 05','CIRCULATION','ACTIVE'),
(2006,501,'DEMO-STF-06','Demo Librarian 06','REFERENCE','ACTIVE');

-- 20,000 deterministic, synthetic loan-history rows. The first 24 are open loans;
-- the remaining rows are returned history spaced at four-hour intervals.
INSERT IGNORE INTO loan (loan_id, copy_id, member_id, checkout_branch_id, checkout_at, due_at, returned_at, renewal_count, loan_status)
SELECT 9000000 + n,
       c.copy_id,
       10001 + MOD(n - 1, 24),
       c.branch_id,
       DATE_ADD('2024-01-01 08:00:00', INTERVAL (n * 4) HOUR),
       DATE_ADD(DATE_ADD('2024-01-01 08:00:00', INTERVAL (n * 4) HOUR), INTERVAL 14 DAY),
       CASE WHEN n <= 24 THEN NULL
            ELSE DATE_ADD(DATE_ADD('2024-01-01 08:00:00', INTERVAL (n * 4) HOUR), INTERVAL 7 DAY) END,
       MOD(n,3),
       CASE WHEN n <= 24 THEN 'OPEN' ELSE 'RETURNED' END
FROM (
  SELECT 10000*a.d + 1000*b.d + 100*c.d + 10*d.d + e.d AS n
  FROM (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2) a
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) c
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) d
  CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
              UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) e
) seq
JOIN physical_copy AS c ON c.copy_id = 50001 + MOD(n - 1, 120)
WHERE n BETWEEN 1 AND 20000;

INSERT IGNORE INTO hold_request (hold_id, title_id, member_id, pickup_branch_id, placed_at, expires_at, queue_position, hold_status) VALUES
(80001,1001,10001,101,'2026-11-20 09:00:00',NULL,1,'QUEUED'),
(80002,1001,10002,102,'2026-11-21 10:00:00',NULL,2,'QUEUED'),
(80003,1002,10003,201,'2026-11-22 11:00:00',NULL,1,'READY'),
(80004,1004,10004,301,'2026-11-23 12:00:00','2026-12-10 12:00:00',NULL,'READY'),
(80005,1008,10005,401,'2026-11-24 13:00:00',NULL,1,'CANCELLED');

INSERT IGNORE INTO fine (fine_id, loan_id, member_id, assessed_at, amount, currency, fine_status) VALUES
(60001,9000025,10001,'2024-02-10 10:00:00',5.00,'CNY','OPEN'),
(60002,9000026,10002,'2024-02-11 10:00:00',2.50,'CNY','PAID'),
(60003,9000027,10003,'2024-02-12 10:00:00',8.00,'CNY','PART_PAID');

INSERT IGNORE INTO fine_payment (payment_id, fine_id, paid_at, amount, payment_method, receipt_code) VALUES
(61001,60002,'2024-02-12 15:30:00',2.50,'ONLINE','DEMO-RECEIPT-61001'),
(61002,60003,'2024-02-13 09:20:00',3.00,'CARD','DEMO-RECEIPT-61002');

INSERT IGNORE INTO digital_item (digital_item_id, title_id, provider_name, provider_asset_key, license_model, max_concurrent_users, license_expires_on, access_status) VALUES
(70001,1001,'Demo E-Resource Provider','DEMO-ASSET-001','CONCURRENT_USER',25,'2027-12-31','ACTIVE'),
(70002,1002,'Demo E-Resource Provider','DEMO-ASSET-002','SUBSCRIPTION',NULL,'2027-06-30','ACTIVE'),
(70003,1003,'Demo Open Collection','DEMO-ASSET-003','OPEN_ACCESS',NULL,NULL,'ACTIVE'),
(70004,1004,'Demo E-Resource Provider','DEMO-ASSET-004','SINGLE_USER',1,'2027-03-31','ACTIVE');

INSERT IGNORE INTO digital_checkout (digital_checkout_id, digital_item_id, member_id, session_started_at, session_ended_at, session_status) VALUES
(71001,70001,10001,'2026-12-01 08:00:00','2026-12-01 08:45:00','CLOSED'),
(71002,70002,10002,'2026-12-02 09:00:00','2026-12-02 09:35:00','CLOSED'),
(71003,70003,10003,'2026-12-03 10:00:00',NULL,'OPEN');

INSERT IGNORE INTO audit_log (audit_id, actor_type, actor_id, action_name, object_type, object_id, occurred_at, request_id) VALUES
(99001,'STAFF',2001,'LOAN_CREATED','LOAN',9000001,'2024-01-01 12:00:00','demo-request-99001'),
(99002,'PATRON',10001,'HOLD_PLACED','HOLD',80001,'2026-11-20 09:00:00','demo-request-99002'),
(99003,'SERVICE',NULL,'CATALOG_SYNC','INSTITUTION',1,'2026-12-01 02:00:00','demo-request-99003');

-- ---------------------------------------------------------------------------
-- Reproducible queries for MySQL Workbench screenshots / course demonstration
-- ---------------------------------------------------------------------------

-- 1. Confirm the network fixture. These are generated demo counts, not live totals.
SELECT (SELECT COUNT(*) FROM institution) AS institutions,
       (SELECT COUNT(*) FROM branch_library) AS branches,
       (SELECT COUNT(*) FROM patron) AS demo_members,
       (SELECT COUNT(*) FROM book_title) AS demo_titles,
       (SELECT COUNT(*) FROM physical_copy) AS demo_copies,
       (SELECT COUNT(*) FROM loan) AS demo_loan_rows;

-- 2. Current loans for one synthetic member, with title and branch context.
SELECT l.loan_id, p.card_number, p.full_name, bt.title, pc.barcode,
       b.branch_name, l.checkout_at, l.due_at
FROM loan AS l
JOIN patron AS p ON p.member_id = l.member_id
JOIN physical_copy AS pc ON pc.copy_id = l.copy_id
JOIN book_title AS bt ON bt.title_id = pc.title_id
JOIN branch_library AS b ON b.branch_id = l.checkout_branch_id
WHERE l.member_id = 10001 AND l.returned_at IS NULL
ORDER BY l.due_at;

-- 3. Indexed plan: the composite key begins with member_id, then returned_at,
--    then due_at, matching the filter and ordering of this selective query.
EXPLAIN
SELECT l.loan_id, bt.title, pc.barcode, l.checkout_at, l.due_at
FROM loan AS l
JOIN physical_copy AS pc ON pc.copy_id = l.copy_id
JOIN book_title AS bt ON bt.title_id = pc.title_id
WHERE l.member_id = 10001 AND l.returned_at IS NULL
ORDER BY l.due_at;

-- 4. Deliberate scan comparison: ignore only the composite loan index. The
--    expected access type for l is ALL (full scan of loan); copy/title joins
--    may still use their primary keys. This is a plan illustration, not a
--    performance benchmark and does not imply that every join scans every table.
EXPLAIN
SELECT l.loan_id, bt.title, pc.barcode, l.checkout_at, l.due_at
FROM loan AS l IGNORE INDEX (idx_loan_member_return_due)
JOIN physical_copy AS pc ON pc.copy_id = l.copy_id
JOIN book_title AS bt ON bt.title_id = pc.title_id
WHERE l.member_id = 10001 AND l.returned_at IS NULL
ORDER BY l.due_at;

-- 5. Hold queue, overdue-loan candidate list, and fine ledger examples.
SELECT h.hold_id, bt.title, p.card_number, b.branch_name, h.placed_at, h.queue_position
FROM hold_request AS h
JOIN book_title AS bt ON bt.title_id = h.title_id
JOIN patron AS p ON p.member_id = h.member_id
JOIN branch_library AS b ON b.branch_id = h.pickup_branch_id
WHERE h.hold_status IN ('QUEUED','READY')
ORDER BY h.title_id, h.placed_at;

SELECT l.loan_id, p.card_number, bt.title, l.due_at,
       DATEDIFF(CURRENT_DATE(), DATE(l.due_at)) AS days_overdue
FROM loan AS l
JOIN patron AS p ON p.member_id = l.member_id
JOIN physical_copy AS pc ON pc.copy_id = l.copy_id
JOIN book_title AS bt ON bt.title_id = pc.title_id
WHERE l.returned_at IS NULL AND l.due_at < NOW()
ORDER BY l.due_at;

SELECT f.fine_id, p.card_number, f.amount, f.currency, f.fine_status,
       COALESCE(SUM(fp.amount),0) AS amount_paid
FROM fine AS f
JOIN patron AS p ON p.member_id = f.member_id
LEFT JOIN fine_payment AS fp ON fp.fine_id = f.fine_id
GROUP BY f.fine_id, p.card_number, f.amount, f.currency, f.fine_status
ORDER BY f.assessed_at;

-- Example checkout transaction pattern (commented to avoid changing the demo):
-- START TRANSACTION;
-- SELECT item_status FROM physical_copy WHERE copy_id = 50100 FOR UPDATE;
-- -- Application must verify the row is AVAILABLE and that the member is eligible.
-- UPDATE physical_copy SET item_status = 'ON_LOAN'
--   WHERE copy_id = 50100 AND item_status = 'AVAILABLE';
-- INSERT INTO loan (loan_id,copy_id,member_id,checkout_branch_id,checkout_at,due_at,returned_at,renewal_count,loan_status)
--   VALUES (99000001,50100,10001,101,NOW(),DATE_ADD(NOW(),INTERVAL 14 DAY),NULL,0,'OPEN');
-- COMMIT;
-- If any check or write fails, issue ROLLBACK instead of COMMIT.
