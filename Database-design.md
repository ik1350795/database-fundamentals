# Library database design

The Eastland Academic Library Network is a fictional consortium. Each branch belongs to one institution. A patron’s home branch must belong to the same institution as the patron, which the composite foreign key enforces.

## Entity groups

| Entity group | Purpose in the library system | Main relationship |
|---|---|---|
| institution / branch_library / staff_member | Institutions, physical sites, and staff assignment | Institution → branch → staff; branch has a unique institution-scoped code |
| patron | Member account, card, home institution and home branch | Patron → loan, hold, fine and digital checkout |
| publisher / author / subject_term / book_title | Normalized bibliographic and authority records | Publisher → title; author and subject links use junction tables |
| title_author / title_subject | Many-to-many creator and subject relationships | Composite keys connect titles to authors and subject terms |
| physical_copy | Each barcode-controlled physical item and its branch status | Title and branch → physical copies; each copy has a unique barcode |
| loan / hold_request | Circulation history and title-level reservation queue | Member + copy → loan; member + title + pickup branch → hold |
| fine / fine_payment | Assessments and payment events | Fine references a loan and member; one fine can have multiple payments |
| digital_item / digital_checkout / audit_log | Licensed resources, access sessions and audit events | Title/member references are retained; audit indexes support object/time lookup |

## Checkout and return

A checkout should be one transaction rather than several unrelated writes. The circulation service begins a transaction, locks the member and candidate copy rows, verifies that the account is active and the copy is available, inserts the loan, marks the copy `ON_LOAN`, and appends an audit event. If any check fails, the transaction rolls back so the inventory status and loan history do not disagree. The row lock matters when two staff desks attempt to issue the same copy at nearly the same time: one transaction must see the committed state before the other can proceed.

A return follows the same discipline: set `returned_at`, update the copy status, close or serve queued holds, and assess any valid fine as one consistent unit of work. The schema’s foreign keys ensure a loan has a member, physical copy and branch; date and status checks catch a number of invalid rows. However, a foreign key alone does not prevent two open loans for the same copy. The application must lock the copy and enforce that business rule in the transaction, or adopt an additional database mechanism suited to the production model. The companion SQL includes a commented transaction pattern for inspection; it is not a running circulation application.

## Index selection

Indexes follow the questions users actually ask. The composite index `idx_loan_member_return_due` begins with `member_id`, continues with `returned_at`, and then `due_at`; it supports finding one reader’s open loans in due-date order. `idx_copy_branch_status_title` helps staff list available copies of a title at a branch, and `idx_hold_title_queue` supports a title’s active reservation queue. Foreign-key and primary-key indexes also support joins. The intended query and the alternative plan that ignores the composite key are both included in `library_lab.sql` so a reviewer can run EXPLAIN directly.

## Table definitions

The following definitions come from [library_lab.sql](library_lab.sql). Each section lists the columns, followed by the keys and integrity constraints.

### institution

```sql
  institution_id INT UNSIGNED NOT NULL,
  institution_code VARCHAR(20) NOT NULL,
  institution_name VARCHAR(120) NOT NULL,
  institution_type VARCHAR(30) NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (institution_id),
  UNIQUE KEY uq_institution_code (institution_code),
  CONSTRAINT chk_institution_type CHECK (institution_type IN ('UNIVERSITY','PUBLIC_LIBRARY_SYSTEM'))
```

### branch_library

```sql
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
```

### staff_member

```sql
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
```

### patron

```sql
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
```

### publisher

```sql
  publisher_id INT UNSIGNED NOT NULL,
  publisher_name VARCHAR(160) NOT NULL,
  country_code CHAR(2) NULL,
  PRIMARY KEY (publisher_id),
  UNIQUE KEY uq_publisher_name (publisher_name)
```

### author

```sql
  author_id INT UNSIGNED NOT NULL,
  display_name VARCHAR(160) NOT NULL,
  authority_key VARCHAR(40) NULL,
  PRIMARY KEY (author_id),
  UNIQUE KEY uq_author_authority (authority_key)
```

### subject_term

```sql
  subject_id INT UNSIGNED NOT NULL,
  subject_code VARCHAR(30) NOT NULL,
  preferred_label VARCHAR(120) NOT NULL,
  PRIMARY KEY (subject_id),
  UNIQUE KEY uq_subject_code (subject_code),
  UNIQUE KEY uq_subject_label (preferred_label)
```

### book_title

```sql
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
```

### title_author

```sql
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
```

### title_subject

```sql
  title_id BIGINT UNSIGNED NOT NULL,
  subject_id INT UNSIGNED NOT NULL,
  PRIMARY KEY (title_id, subject_id),
  KEY idx_title_subject_subject (subject_id, title_id),
  CONSTRAINT fk_title_subject_title FOREIGN KEY (title_id)
    REFERENCES book_title (title_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_title_subject_subject FOREIGN KEY (subject_id)
    REFERENCES subject_term (subject_id) ON UPDATE RESTRICT ON DELETE RESTRICT
```

### physical_copy

```sql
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
```

### loan

```sql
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
```

### hold_request

```sql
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
```

### fine

```sql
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
```

### fine_payment

```sql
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
```

### digital_item

```sql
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
```

### digital_checkout

```sql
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
```

### audit_log

```sql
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
```
