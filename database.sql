```sql
/* ========================================================================
   TACHY Dynamic Website CMS (VAPT-READY) — COMPLETE DATABASE STRUCTURE
   Target: MySQL 8.0+ / MariaDB 10.5+
   Engine: InnoDB | Charset: utf8mb4 | Collation: utf8mb4_unicode_ci

   NOTES (IMPORTANT)
   - Multi-institute isolation: EVERY business table has institute_id + indexes.
   - Uploads: store metadata only; files should be outside webroot.
   - JSON: uses LONGTEXT for best MySQL/MariaDB compatibility; validate in app.
   - Use least-privilege MySQL user grants (see bottom).

   You can use ONE database for client installs (CLIENT schema below),
   and a SEPARATE database for the MAIN LICENSING AUTHORITY server.
   ======================================================================== */

SET NAMES utf8mb4;
SET time_zone = '+00:00';
SET sql_mode = 'STRICT_TRANS_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';

/* ========================================================================
   1) CLIENT WEBSITE DATABASE (CMS + Admissions + Careers + Disclosures)
   ======================================================================== */

/* Optional:
CREATE DATABASE IF NOT EXISTS tachy_cms
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE tachy_cms;
*/

-- ----------------------------
-- CORE: institutes + domains
-- ----------------------------

CREATE TABLE IF NOT EXISTS institutes (
  id                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  code              VARCHAR(32)  NOT NULL,                 -- short internal code
  name              VARCHAR(190) NOT NULL,
  institute_type    VARCHAR(24)  NOT NULL,                 -- playschool|school|college|university
  status            VARCHAR(20)  NOT NULL DEFAULT 'active',-- active|suspended|terminated
  timezone          VARCHAR(64)  NOT NULL DEFAULT 'Asia/Kolkata',
  locale            VARCHAR(16)  NOT NULL DEFAULT 'en_IN',
  logo_media_id     BIGINT UNSIGNED NULL,                  -- references media.id (no FK to avoid cycles)
  address_line1     VARCHAR(190) NULL,
  address_line2     VARCHAR(190) NULL,
  city              VARCHAR(64)  NULL,
  state             VARCHAR(64)  NULL,
  country           VARCHAR(64)  NULL,
  pincode           VARCHAR(16)  NULL,
  phone             VARCHAR(32)  NULL,
  email             VARCHAR(190) NULL,
  created_at        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_institutes_code (code),
  KEY idx_institutes_type_status (institute_type, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS institute_domains (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id BIGINT UNSIGNED NOT NULL,
  domain       VARCHAR(190) NOT NULL,        -- hostname only (no scheme), e.g. school.com
  is_primary   TINYINT(1) NOT NULL DEFAULT 0,
  is_active    TINYINT(1) NOT NULL DEFAULT 1,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_domains_domain (domain),
  KEY idx_domains_institute (institute_id, is_active, is_primary),
  CONSTRAINT fk_domains_institute
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------
-- RBAC: roles, permissions, users
-- ---------------------------------

CREATE TABLE IF NOT EXISTS roles (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id BIGINT UNSIGNED NOT NULL,
  slug         VARCHAR(64)  NOT NULL,   -- institute_admin|editor|publisher|counselor|hr|auditor
  name         VARCHAR(100) NOT NULL,
  is_system    TINYINT(1)   NOT NULL DEFAULT 0, -- system roles created by seed/migrations
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_roles_inst_slug (institute_id, slug),
  KEY idx_roles_inst (institute_id),
  CONSTRAINT fk_roles_institute
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS permissions (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  slug         VARCHAR(120) NOT NULL,   -- e.g. cms.pages.read, admissions.applications.update
  name         VARCHAR(190) NOT NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_permissions_slug (slug)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS role_permissions (
  role_id       BIGINT UNSIGNED NOT NULL,
  permission_id BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (role_id, permission_id),
  CONSTRAINT fk_rp_role
    FOREIGN KEY (role_id) REFERENCES roles(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_rp_perm
    FOREIGN KEY (permission_id) REFERENCES permissions(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS users (
  id                 BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id        BIGINT UNSIGNED NOT NULL,
  email              VARCHAR(190) NOT NULL,
  phone              VARCHAR(32)  NULL,
  name               VARCHAR(190) NOT NULL,
  password_hash      VARCHAR(255) NOT NULL,
  status             VARCHAR(20)  NOT NULL DEFAULT 'active', -- active|disabled
  last_login_at      DATETIME NULL,
  last_login_ip      VARBINARY(16) NULL,                     -- INET6_ATON()
  created_at         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_users_inst_email (institute_id, email),
  KEY idx_users_inst_status (institute_id, status),
  CONSTRAINT fk_users_institute
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS user_roles (
  user_id BIGINT UNSIGNED NOT NULL,
  role_id BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (user_id, role_id),
  CONSTRAINT fk_ur_user
    FOREIGN KEY (user_id) REFERENCES users(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_ur_role
    FOREIGN KEY (role_id) REFERENCES roles(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Auth: password reset tokens (one-time + expiry)
CREATE TABLE IF NOT EXISTS password_resets (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id   BIGINT UNSIGNED NOT NULL,
  user_id        BIGINT UNSIGNED NOT NULL,
  token_hash     CHAR(64) NOT NULL,        -- store SHA-256 hash of token
  expires_at     DATETIME NOT NULL,
  used_at        DATETIME NULL,
  created_ip     VARBINARY(16) NULL,
  user_agent     VARCHAR(255) NULL,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_pr_token_hash (token_hash),
  KEY idx_pr_inst_user (institute_id, user_id, expires_at),
  CONSTRAINT fk_pr_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_pr_user
    FOREIGN KEY (user_id) REFERENCES users(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Sessions (DB-backed optional; good for central invalidation)
CREATE TABLE IF NOT EXISTS sessions (
  id            CHAR(64) NOT NULL,         -- session_id
  institute_id   BIGINT UNSIGNED NOT NULL,
  user_id        BIGINT UNSIGNED NULL,
  ip             VARBINARY(16) NULL,
  user_agent     VARCHAR(255) NULL,
  payload        MEDIUMTEXT NOT NULL,       -- serialized/JSON
  last_activity  DATETIME NOT NULL,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_sessions_inst_user (institute_id, user_id),
  KEY idx_sessions_last_activity (last_activity),
  CONSTRAINT fk_sessions_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_sessions_user
    FOREIGN KEY (user_id) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- SECURITY: audit logs + rate limits
-- ----------------------------

CREATE TABLE IF NOT EXISTS audit_logs (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id   BIGINT UNSIGNED NOT NULL,
  actor_user_id  BIGINT UNSIGNED NULL,
  action        VARCHAR(80)  NOT NULL,      -- e.g. "cms.page.publish"
  entity_type   VARCHAR(80)  NOT NULL,      -- e.g. "page"
  entity_id     BIGINT UNSIGNED NULL,
  success       TINYINT(1)   NOT NULL DEFAULT 1,
  ip            VARBINARY(16) NULL,
  user_agent    VARCHAR(255) NULL,
  meta_json     LONGTEXT NULL,              -- extra details (sanitize)
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_audit_inst_time (institute_id, created_at),
  KEY idx_audit_entity (entity_type, entity_id),
  KEY idx_audit_actor (actor_user_id, created_at),
  CONSTRAINT fk_audit_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_audit_actor
    FOREIGN KEY (actor_user_id) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Rate limit buckets (login/admission/career/upload/webhooks/licensing fetch)
CREATE TABLE IF NOT EXISTS rate_limits (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id   BIGINT UNSIGNED NULL,      -- may be NULL for pre-resolve endpoints
  bucket        VARCHAR(80) NOT NULL,       -- e.g. "login", "admission_submit"
  subject_key   VARCHAR(190) NOT NULL,      -- IP/email/device fingerprint key
  window_start  DATETIME NOT NULL,
  hits          INT UNSIGNED NOT NULL DEFAULT 0,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_rl_bucket_subject_window (bucket, subject_key, window_start),
  KEY idx_rl_inst_bucket (institute_id, bucket),
  KEY idx_rl_window (window_start)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- THEMES / TEMPLATE SWITCHER
-- ----------------------------

CREATE TABLE IF NOT EXISTS themes (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  slug         VARCHAR(64)  NOT NULL,    -- folder name
  name         VARCHAR(120) NOT NULL,
  min_tier     VARCHAR(20)  NOT NULL DEFAULT 'Basic', -- Basic|Pro|Premium
  is_active    TINYINT(1)   NOT NULL DEFAULT 1,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_themes_slug (slug),
  KEY idx_themes_active (is_active, min_tier)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Institute-level theme selection + settings (content stays separate)
CREATE TABLE IF NOT EXISTS institute_theme (
  institute_id  BIGINT UNSIGNED NOT NULL,
  theme_id      BIGINT UNSIGNED NOT NULL,
  settings_json LONGTEXT NULL,            -- colors/fonts/header/footer variants etc.
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (institute_id),
  KEY idx_it_theme (theme_id),
  CONSTRAINT fk_it_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_it_theme
    FOREIGN KEY (theme_id) REFERENCES themes(id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Module flags / tier gating (feature toggles per institute)
CREATE TABLE IF NOT EXISTS institute_features (
  institute_id  BIGINT UNSIGNED NOT NULL,
  tier          VARCHAR(20) NOT NULL DEFAULT 'Basic', -- Basic|Pro|Premium
  modules_json  LONGTEXT NULL,                         -- { "admissions":true, "careers":true ... }
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (institute_id),
  CONSTRAINT fk_if_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- CMS: pages + page sections + SEO + scheduling workflow
-- ----------------------------

CREATE TABLE IF NOT EXISTS pages (
  id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id     BIGINT UNSIGNED NOT NULL,
  slug            VARCHAR(190) NOT NULL,         -- clean URL path segment(s) stored normalized
  title           VARCHAR(190) NOT NULL,
  status          VARCHAR(20)  NOT NULL DEFAULT 'draft', -- draft|review|published|archived
  published_at    DATETIME NULL,
  unpublished_at  DATETIME NULL,
  scheduled_publish_at   DATETIME NULL,
  scheduled_unpublish_at DATETIME NULL,

  -- SEO fields
  seo_title       VARCHAR(190) NULL,
  seo_description VARCHAR(255) NULL,
  canonical_url   VARCHAR(255) NULL,
  robots          VARCHAR(50)  NULL,             -- index,follow / noindex,nofollow
  og_json         LONGTEXT NULL,                 -- OG/Twitter tags as JSON
  schema_json     LONGTEXT NULL,                 -- page-specific JSON-LD overrides/additions

  created_by      BIGINT UNSIGNED NULL,
  updated_by      BIGINT UNSIGNED NULL,
  created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_pages_inst_slug (institute_id, slug),
  KEY idx_pages_inst_status (institute_id, status, published_at),
  KEY idx_pages_schedule (scheduled_publish_at, scheduled_unpublish_at),
  CONSTRAINT fk_pages_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_pages_created_by
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT fk_pages_updated_by
    FOREIGN KEY (updated_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Sections: each page has ordered blocks (hero/text/cards/faq/gallery/cta/stats etc.)
CREATE TABLE IF NOT EXISTS page_sections (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  page_id      BIGINT UNSIGNED NOT NULL,
  sort_order   INT UNSIGNED NOT NULL DEFAULT 0,
  section_type VARCHAR(40) NOT NULL,          -- allowlist in app
  data_json    LONGTEXT NOT NULL,             -- section payload JSON
  is_enabled   TINYINT(1) NOT NULL DEFAULT 1,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_sections_page (page_id, sort_order),
  KEY idx_sections_inst (institute_id, page_id),
  CONSTRAINT fk_sections_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_sections_page
    FOREIGN KEY (page_id) REFERENCES pages(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Revisions (light versioning)
CREATE TABLE IF NOT EXISTS page_revisions (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  page_id      BIGINT UNSIGNED NOT NULL,
  version_no   INT UNSIGNED NOT NULL,
  snapshot_json LONGTEXT NOT NULL,           -- full page+sections snapshot
  created_by   BIGINT UNSIGNED NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_rev_page_version (page_id, version_no),
  KEY idx_rev_inst_page (institute_id, page_id, created_at),
  CONSTRAINT fk_rev_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_rev_page
    FOREIGN KEY (page_id) REFERENCES pages(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_rev_user
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- MENU BUILDER (nested)
-- ----------------------------

CREATE TABLE IF NOT EXISTS menus (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  slug         VARCHAR(64)  NOT NULL,       -- primary, footer, etc.
  name         VARCHAR(120) NOT NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_menus_inst_slug (institute_id, slug),
  KEY idx_menus_inst (institute_id),
  CONSTRAINT fk_menus_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS menu_items (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id   BIGINT UNSIGNED NOT NULL,
  menu_id        BIGINT UNSIGNED NOT NULL,
  parent_id      BIGINT UNSIGNED NULL,
  sort_order     INT UNSIGNED NOT NULL DEFAULT 0,
  title          VARCHAR(190) NOT NULL,
  item_type      VARCHAR(20)  NOT NULL DEFAULT 'url',  -- url|page
  url            VARCHAR(255) NULL,                    -- for item_type=url
  page_id        BIGINT UNSIGNED NULL,                 -- for item_type=page
  new_tab        TINYINT(1) NOT NULL DEFAULT 0,
  is_enabled     TINYINT(1) NOT NULL DEFAULT 1,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_menu_items_menu_parent (menu_id, parent_id, sort_order),
  KEY idx_menu_items_inst (institute_id, menu_id),
  CONSTRAINT fk_mi_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_mi_menu
    FOREIGN KEY (menu_id) REFERENCES menus(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_mi_parent
    FOREIGN KEY (parent_id) REFERENCES menu_items(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_mi_page
    FOREIGN KEY (page_id) REFERENCES pages(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- MEDIA LIBRARY (Images + PDFs) + secure attachments
-- ----------------------------

CREATE TABLE IF NOT EXISTS media (
  id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id     BIGINT UNSIGNED NOT NULL,
  storage_disk    VARCHAR(32) NOT NULL DEFAULT 'local',  -- local/s3/etc.
  storage_path    VARCHAR(255) NOT NULL,                 -- path outside webroot
  original_name   VARCHAR(255) NOT NULL,
  mime_type       VARCHAR(120) NOT NULL,
  ext             VARCHAR(16)  NOT NULL,
  size_bytes      BIGINT UNSIGNED NOT NULL DEFAULT 0,
  sha256          CHAR(64) NULL,                         -- optional signature
  width           INT UNSIGNED NULL,
  height          INT UNSIGNED NULL,
  is_image        TINYINT(1) NOT NULL DEFAULT 0,
  is_public       TINYINT(1) NOT NULL DEFAULT 0,         -- still served via controller; not direct
  alt_text        VARCHAR(190) NULL,                     -- REQUIRED for images in UI
  title           VARCHAR(190) NULL,
  tags_csv        VARCHAR(255) NULL,
  created_by      BIGINT UNSIGNED NULL,
  created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_media_inst_type (institute_id, is_image, created_at),
  KEY idx_media_inst_mime (institute_id, mime_type),
  CONSTRAINT fk_media_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_media_user
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Generic entity attachment mapping (notices/events/pages/downloads/admissions/careers/disclosures)
CREATE TABLE IF NOT EXISTS entity_media (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id   BIGINT UNSIGNED NOT NULL,
  entity_type   VARCHAR(40) NOT NULL,     -- e.g. "notice","event","admission_application"
  entity_id     BIGINT UNSIGNED NOT NULL,
  media_id      BIGINT UNSIGNED NOT NULL,
  purpose       VARCHAR(40) NULL,         -- cover, attachment, gallery, resume, tc, etc.
  sort_order    INT UNSIGNED NOT NULL DEFAULT 0,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_entity_media (entity_type, entity_id, media_id, purpose),
  KEY idx_em_inst_entity (institute_id, entity_type, entity_id),
  KEY idx_em_media (media_id),
  CONSTRAINT fk_em_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_em_media
    FOREIGN KEY (media_id) REFERENCES media(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- NOTICE BOARD (mandatory)
-- ----------------------------

CREATE TABLE IF NOT EXISTS notice_categories (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  name         VARCHAR(120) NOT NULL,
  slug         VARCHAR(120) NOT NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_notice_cat_inst_slug (institute_id, slug),
  KEY idx_notice_cat_inst (institute_id),
  CONSTRAINT fk_notice_cat_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS notices (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  category_id  BIGINT UNSIGNED NULL,
  title        VARCHAR(190) NOT NULL,
  slug         VARCHAR(190) NOT NULL,
  body_html    MEDIUMTEXT NULL,            -- sanitize allowlist in app
  is_pinned    TINYINT(1) NOT NULL DEFAULT 0,
  is_important TINYINT(1) NOT NULL DEFAULT 0,
  show_on_home_ticker TINYINT(1) NOT NULL DEFAULT 0,
  status       VARCHAR(20) NOT NULL DEFAULT 'draft', -- draft|published|archived
  published_at DATETIME NULL,
  scheduled_publish_at   DATETIME NULL,
  scheduled_unpublish_at DATETIME NULL,
  created_by   BIGINT UNSIGNED NULL,
  updated_by   BIGINT UNSIGNED NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_notices_inst_slug (institute_id, slug),
  KEY idx_notices_inst_pub (institute_id, status, published_at),
  KEY idx_notices_flags (institute_id, is_pinned, is_important, show_on_home_ticker),
  CONSTRAINT fk_notices_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_notices_cat
    FOREIGN KEY (category_id) REFERENCES notice_categories(id)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT fk_notices_created_by
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT fk_notices_updated_by
    FOREIGN KEY (updated_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Optional: visibility scoping (branch/program/class); stored as JSON filter rules
CREATE TABLE IF NOT EXISTS notice_visibility (
  notice_id     BIGINT UNSIGNED NOT NULL,
  institute_id  BIGINT UNSIGNED NOT NULL,
  rules_json    LONGTEXT NULL, -- e.g. { "program_ids":[1,2], "branch_ids":[...] }
  PRIMARY KEY (notice_id),
  CONSTRAINT fk_nv_notice
    FOREIGN KEY (notice_id) REFERENCES notices(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_nv_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- EVENTS
-- ----------------------------

CREATE TABLE IF NOT EXISTS events (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  title        VARCHAR(190) NOT NULL,
  slug         VARCHAR(190) NOT NULL,
  description_html MEDIUMTEXT NULL,      -- sanitize allowlist
  location     VARCHAR(190) NULL,
  start_at     DATETIME NOT NULL,
  end_at       DATETIME NULL,
  status       VARCHAR(20) NOT NULL DEFAULT 'draft', -- draft|published|archived
  published_at DATETIME NULL,
  created_by   BIGINT UNSIGNED NULL,
  updated_by   BIGINT UNSIGNED NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_events_inst_slug (institute_id, slug),
  KEY idx_events_inst_time (institute_id, start_at),
  KEY idx_events_inst_status (institute_id, status, published_at),
  CONSTRAINT fk_events_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_events_created_by
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT fk_events_updated_by
    FOREIGN KEY (updated_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- GALLERY (albums + items)
-- ----------------------------

CREATE TABLE IF NOT EXISTS gallery_albums (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  title        VARCHAR(190) NOT NULL,
  slug         VARCHAR(190) NOT NULL,
  description  VARCHAR(255) NULL,
  status       VARCHAR(20) NOT NULL DEFAULT 'draft', -- draft|published|archived
  published_at DATETIME NULL,
  created_by   BIGINT UNSIGNED NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_gallery_inst_slug (institute_id, slug),
  KEY idx_gallery_inst_status (institute_id, status, published_at),
  CONSTRAINT fk_gallery_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_gallery_user
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS gallery_items (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  album_id     BIGINT UNSIGNED NOT NULL,
  media_id     BIGINT UNSIGNED NOT NULL,
  caption      VARCHAR(190) NULL,
  sort_order   INT UNSIGNED NOT NULL DEFAULT 0,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_gallery_album_media (album_id, media_id),
  KEY idx_gallery_items_album (album_id, sort_order),
  CONSTRAINT fk_gi_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_gi_album
    FOREIGN KEY (album_id) REFERENCES gallery_albums(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_gi_media
    FOREIGN KEY (media_id) REFERENCES media(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------
-- DOWNLOADS (documents)
-- ----------------------------

CREATE TABLE IF NOT EXISTS downloads (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  title        VARCHAR(190) NOT NULL,
  slug         VARCHAR(190) NOT NULL,
  description  VARCHAR(255) NULL,
  status       VARCHAR(20) NOT NULL DEFAULT 'draft', -- draft|published|archived
  published_at DATETIME NULL,
  created_by   BIGINT UNSIGNED NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_downloads_inst_slug (institute_id, slug),
  KEY idx_downloads_inst_status (institute_id, status, published_at),
  CONSTRAINT fk_downloads_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_downloads_user
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- download_files via entity_media (entity_type="download", purpose="file")

-- ----------------------------
-- SEO: robots.txt + sitemap settings
-- ----------------------------

CREATE TABLE IF NOT EXISTS seo_settings (
  institute_id   BIGINT UNSIGNED NOT NULL,
  robots_txt     MEDIUMTEXT NULL,
  sitemap_enabled TINYINT(1) NOT NULL DEFAULT 1,
  updated_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (institute_id),
  CONSTRAINT fk_seo_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ======================================================================
-- ONLINE ADMISSION (mandatory) + Razorpay orders + webhooks idempotency
-- ======================================================================

-- Program / Class master (per institute)
CREATE TABLE IF NOT EXISTS programs (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  name         VARCHAR(120) NOT NULL,     -- e.g. "Nursery", "BCA", "Class 1"
  code         VARCHAR(32)  NULL,
  sort_order   INT UNSIGNED NOT NULL DEFAULT 0,
  is_active    TINYINT(1) NOT NULL DEFAULT 1,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_program_inst_name (institute_id, name),
  KEY idx_program_inst_active (institute_id, is_active, sort_order),
  CONSTRAINT fk_program_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Admission form configuration (multi-step, configurable fields)
CREATE TABLE IF NOT EXISTS admission_forms (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  program_id   BIGINT UNSIGNED NULL,      -- if NULL, applies to all programs
  name         VARCHAR(190) NOT NULL,     -- "Admission Form 2026"
  status       VARCHAR(20) NOT NULL DEFAULT 'active', -- active|inactive
  steps_json   LONGTEXT NOT NULL,         -- step definitions, field groups, validations
  created_by   BIGINT UNSIGNED NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_forms_inst_status (institute_id, status),
  KEY idx_forms_inst_program (institute_id, program_id),
  CONSTRAINT fk_forms_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_forms_program
    FOREIGN KEY (program_id) REFERENCES programs(id)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT fk_forms_user
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Applicant save/resume sessions (public users without account)
CREATE TABLE IF NOT EXISTS admission_drafts (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  form_id      BIGINT UNSIGNED NOT NULL,
  program_id   BIGINT UNSIGNED NULL,
  draft_token_hash CHAR(64) NOT NULL,     -- SHA-256 of resume token
  data_json    LONGTEXT NOT NULL,         -- partially filled form data
  last_step    INT UNSIGNED NOT NULL DEFAULT 1,
  expires_at   DATETIME NOT NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_adraft_token (draft_token_hash),
  KEY idx_adraft_inst_exp (institute_id, expires_at),
  CONSTRAINT fk_adraft_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_adraft_form
    FOREIGN KEY (form_id) REFERENCES admission_forms(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_adraft_program
    FOREIGN KEY (program_id) REFERENCES programs(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Final applications
CREATE TABLE IF NOT EXISTS admission_applications (
  id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id     BIGINT UNSIGNED NOT NULL,
  form_id         BIGINT UNSIGNED NOT NULL,
  program_id      BIGINT UNSIGNED NULL,
  application_no  VARCHAR(32) NOT NULL,          -- generated unique per institute
  applicant_name  VARCHAR(190) NOT NULL,
  applicant_email VARCHAR(190) NULL,
  applicant_phone VARCHAR(32)  NULL,

  status          VARCHAR(30) NOT NULL DEFAULT 'new',
  -- new|payment_pending|paid|under_review|shortlisted|approved|rejected|confirmed
  payment_status  VARCHAR(20) NOT NULL DEFAULT 'unpaid', -- unpaid|pending|paid|failed|refunded

  assigned_counselor_id BIGINT UNSIGNED NULL,
  counselor_notes  MEDIUMTEXT NULL,

  data_json       LONGTEXT NOT NULL,             -- full submitted data
  submitted_ip    VARBINARY(16) NULL,
  submitted_ua    VARCHAR(255) NULL,

  submitted_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_app_inst_no (institute_id, application_no),
  KEY idx_app_inst_status (institute_id, status, submitted_at),
  KEY idx_app_inst_program (institute_id, program_id, submitted_at),
  KEY idx_app_counselor (institute_id, assigned_counselor_id, status),
  CONSTRAINT fk_app_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_app_form
    FOREIGN KEY (form_id) REFERENCES admission_forms(id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_app_program
    FOREIGN KEY (program_id) REFERENCES programs(id)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT fk_app_counselor
    FOREIGN KEY (assigned_counselor_id) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Application document requirements and uploads are linked via entity_media:
-- entity_type="admission_application" with purpose="photo|tc|marksheet|..." etc.

-- Razorpay settings per institute (keys NEVER exposed in frontend)
CREATE TABLE IF NOT EXISTS payment_gateway_settings (
  institute_id    BIGINT UNSIGNED NOT NULL,
  provider        VARCHAR(30) NOT NULL DEFAULT 'razorpay',
  key_id          VARCHAR(190) NOT NULL,          -- store encrypted in app if possible
  key_secret      VARCHAR(190) NOT NULL,          -- store encrypted in app if possible
  webhook_secret  VARCHAR(190) NOT NULL,          -- store encrypted in app if possible
  is_enabled      TINYINT(1) NOT NULL DEFAULT 1,
  updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (institute_id),
  CONSTRAINT fk_pgs_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Orders created server-side (Razorpay order) — idempotent with unique order_id
CREATE TABLE IF NOT EXISTS admission_payments (
  id                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id       BIGINT UNSIGNED NOT NULL,
  application_id     BIGINT UNSIGNED NOT NULL,

  purpose            VARCHAR(40) NOT NULL DEFAULT 'application_fee', -- application_fee|admission_installment
  currency           CHAR(3) NOT NULL DEFAULT 'INR',
  amount_paise       BIGINT UNSIGNED NOT NULL,                       -- store in paise
  status             VARCHAR(20) NOT NULL DEFAULT 'created',         -- created|paid|failed|refunded
  receipt_no         VARCHAR(40) NULL,                               -- printable receipt number

  razorpay_order_id  VARCHAR(64) NOT NULL,
  razorpay_payment_id VARCHAR(64) NULL,
  razorpay_signature VARCHAR(190) NULL,

  created_ip         VARBINARY(16) NULL,
  created_ua         VARCHAR(255) NULL,

  created_at         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_pay_rzp_order (razorpay_order_id),
  KEY idx_pay_inst_app (institute_id, application_id, created_at),
  KEY idx_pay_status (institute_id, status, created_at),
  CONSTRAINT fk_pay_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_pay_app
    FOREIGN KEY (application_id) REFERENCES admission_applications(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Webhook events log for idempotency (source of truth)
CREATE TABLE IF NOT EXISTS payment_webhook_events (
  id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id    BIGINT UNSIGNED NOT NULL,
  provider       VARCHAR(30) NOT NULL DEFAULT 'razorpay',
  event_id       VARCHAR(100) NOT NULL,            -- Razorpay event id (unique)
  event_type     VARCHAR(100) NOT NULL,            -- payment.captured, order.paid etc
  signature_valid TINYINT(1) NOT NULL DEFAULT 0,
  payload_json   LONGTEXT NOT NULL,
  processed_at   DATETIME NULL,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_webhook_event (provider, event_id),
  KEY idx_webhook_inst_time (institute_id, created_at),
  CONSTRAINT fk_webhook_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ======================================================================
-- CAREERS / JOB POSTS (mandatory)
-- ======================================================================

CREATE TABLE IF NOT EXISTS job_posts (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  title        VARCHAR(190) NOT NULL,
  slug         VARCHAR(190) NOT NULL,
  location     VARCHAR(190) NULL,
  department   VARCHAR(120) NULL,
  employment_type VARCHAR(60) NULL,        -- full-time/part-time/contract
  description_html MEDIUMTEXT NULL,        -- sanitize allowlist
  status       VARCHAR(20) NOT NULL DEFAULT 'draft', -- draft|published|closed|archived
  open_at      DATETIME NULL,
  close_at     DATETIME NULL,
  created_by   BIGINT UNSIGNED NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_jobs_inst_slug (institute_id, slug),
  KEY idx_jobs_inst_status (institute_id, status, open_at),
  KEY idx_jobs_schedule (open_at, close_at),
  CONSTRAINT fk_jobs_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_jobs_user
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS job_applicants (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  job_id       BIGINT UNSIGNED NOT NULL,
  name         VARCHAR(190) NOT NULL,
  email        VARCHAR(190) NULL,
  phone        VARCHAR(32)  NULL,
  status       VARCHAR(20) NOT NULL DEFAULT 'new', -- new|shortlisted|interviewed|selected|rejected
  consent_privacy TINYINT(1) NOT NULL DEFAULT 0,
  notes        MEDIUMTEXT NULL,
  data_json    LONGTEXT NULL,                 -- custom questions
  submitted_ip VARBINARY(16) NULL,
  submitted_ua VARCHAR(255) NULL,
  submitted_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_applicants_job (job_id, status, submitted_at),
  KEY idx_applicants_inst (institute_id, submitted_at),
  CONSTRAINT fk_applicants_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_applicants_job
    FOREIGN KEY (job_id) REFERENCES job_posts(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Applicant resume upload via entity_media:
-- entity_type="job_applicant" purpose="resume"

-- ======================================================================
-- COMPLIANCE & DISCLOSURES (Disclosure Packs + versioning)
-- ======================================================================

CREATE TABLE IF NOT EXISTS disclosure_packs (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  pack_type    VARCHAR(30) NOT NULL,      -- school|ugc_hei|naac
  title        VARCHAR(190) NOT NULL,
  is_public    TINYINT(1) NOT NULL DEFAULT 1,
  status       VARCHAR(20) NOT NULL DEFAULT 'active', -- active|archived
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_packs_inst (institute_id, pack_type, is_public),
  CONSTRAINT fk_packs_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Fixed disclosure fields/slots per pack (define structure)
CREATE TABLE IF NOT EXISTS disclosure_fields (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  pack_id      BIGINT UNSIGNED NOT NULL,
  institute_id  BIGINT UNSIGNED NOT NULL,
  field_key    VARCHAR(120) NOT NULL,    -- unique key within pack
  label        VARCHAR(190) NOT NULL,
  field_type   VARCHAR(30) NOT NULL,     -- text|textarea|url|date|document
  is_required  TINYINT(1) NOT NULL DEFAULT 0,
  is_public    TINYINT(1) NOT NULL DEFAULT 1,
  sort_order   INT UNSIGNED NOT NULL DEFAULT 0,
  help_text    VARCHAR(255) NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_pack_field_key (pack_id, field_key),
  KEY idx_fields_pack (pack_id, sort_order),
  CONSTRAINT fk_fields_pack
    FOREIGN KEY (pack_id) REFERENCES disclosure_packs(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_fields_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Values for fields (text/url/date) + link to docs via entity_media for field_key documents
CREATE TABLE IF NOT EXISTS disclosure_values (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id  BIGINT UNSIGNED NOT NULL,
  pack_id      BIGINT UNSIGNED NOT NULL,
  field_id     BIGINT UNSIGNED NOT NULL,
  value_text   MEDIUMTEXT NULL,
  value_date   DATE NULL,
  value_url    VARCHAR(255) NULL,
  is_public    TINYINT(1) NOT NULL DEFAULT 1,
  updated_by   BIGINT UNSIGNED NULL,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_pack_field_value (pack_id, field_id),
  KEY idx_values_pack (pack_id),
  CONSTRAINT fk_values_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_values_pack
    FOREIGN KEY (pack_id) REFERENCES disclosure_packs(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_values_field
    FOREIGN KEY (field_id) REFERENCES disclosure_fields(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_values_user
    FOREIGN KEY (updated_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Document versioning for critical disclosure docs (lightweight)
CREATE TABLE IF NOT EXISTS disclosure_doc_versions (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id   BIGINT UNSIGNED NOT NULL,
  pack_id        BIGINT UNSIGNED NOT NULL,
  field_id       BIGINT UNSIGNED NULL,     -- optional: tie to a field slot
  title          VARCHAR(190) NOT NULL,
  media_id       BIGINT UNSIGNED NOT NULL,
  version_no     INT UNSIGNED NOT NULL DEFAULT 1,
  is_public      TINYINT(1) NOT NULL DEFAULT 1,
  uploaded_by    BIGINT UNSIGNED NULL,
  uploaded_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_docver_unique (pack_id, field_id, media_id, version_no),
  KEY idx_docver_pack (pack_id, uploaded_at),
  CONSTRAINT fk_docver_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_docver_pack
    FOREIGN KEY (pack_id) REFERENCES disclosure_packs(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_docver_field
    FOREIGN KEY (field_id) REFERENCES disclosure_fields(id)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT fk_docver_media
    FOREIGN KEY (media_id) REFERENCES media(id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_docver_user
    FOREIGN KEY (uploaded_by) REFERENCES users(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ======================================================================
-- LICENSING ENFORCEMENT (CLIENT SIDE) — cannot be bypassed by DB flags
-- ======================================================================

CREATE TABLE IF NOT EXISTS license_state (
  institute_id      BIGINT UNSIGNED NOT NULL,
  site_id           VARCHAR(64) NOT NULL,
  license_key_hash  CHAR(64) NOT NULL,       -- SHA-256 of license_key (never store plain)
  authority_base_url VARCHAR(255) NOT NULL,
  public_key_pem    MEDIUMTEXT NOT NULL,     -- authority public key for signature verify
  token_cache       MEDIUMTEXT NULL,         -- signed token (JWT-like / custom)
  token_expires_at  DATETIME NULL,
  last_fetch_at     DATETIME NULL,
  last_ok_at        DATETIME NULL,
  offline_grace_days INT UNSIGNED NOT NULL DEFAULT 5,
  created_at        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (institute_id),
  CONSTRAINT fk_ls_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS license_checks_log (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  institute_id   BIGINT UNSIGNED NOT NULL,
  checked_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  result         VARCHAR(20) NOT NULL,       -- ok|expired|inactive|fetch_failed|sig_invalid
  detail         VARCHAR(255) NULL,
  ip             VARBINARY(16) NULL,
  user_agent     VARCHAR(255) NULL,
  PRIMARY KEY (id),
  KEY idx_lcl_inst_time (institute_id, checked_at),
  CONSTRAINT fk_lcl_inst
    FOREIGN KEY (institute_id) REFERENCES institutes(id)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ======================================================================
-- SEED BASE (minimal safe defaults)
-- ======================================================================

-- Default system permissions (extend in migrations as needed)
INSERT IGNORE INTO permissions (slug, name) VALUES
('cms.pages.read','Read pages'),
('cms.pages.write','Create/Update pages'),
('cms.pages.publish','Publish pages'),
('cms.menus.manage','Manage menus'),
('cms.media.manage','Manage media'),
('cms.notices.manage','Manage notices'),
('cms.events.manage','Manage events'),
('cms.gallery.manage','Manage gallery'),
('cms.downloads.manage','Manage downloads'),
('admissions.read','Read admissions'),
('admissions.update','Update admissions'),
('admissions.export','Export admissions'),
('careers.jobs.manage','Manage job posts'),
('careers.applicants.manage','Manage applicants'),
('disclosures.manage','Manage disclosures'),
('security.audit.read','Read audit logs'),
('seo.manage','Manage SEO settings');

-- ========================================================================
-- 2) MAIN LICENSING AUTHORITY DATABASE (MASTER SERVER ONLY)
-- ======================================================================== */

/* Optional:
CREATE DATABASE IF NOT EXISTS tachy_licensing
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE tachy_licensing;
*/

CREATE TABLE IF NOT EXISTS authority_admins (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  email         VARCHAR(190) NOT NULL,
  name          VARCHAR(190) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  status        VARCHAR(20) NOT NULL DEFAULT 'active', -- active|disabled
  last_login_at DATETIME NULL,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_auth_admin_email (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS licensed_sites (
  id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  site_id         VARCHAR(64) NOT NULL,         -- public identifier (bind token)
  customer_name   VARCHAR(190) NOT NULL,
  institute_name  VARCHAR(190) NOT NULL,
  institute_type  VARCHAR(24)  NOT NULL,
  status          VARCHAR(20)  NOT NULL DEFAULT 'active', -- active|suspended|terminated
  plan_tier       VARCHAR(20)  NOT NULL DEFAULT 'Basic',  -- Basic|Pro|Premium
  module_flags_json LONGTEXT NULL,
  expiry_at       DATETIME NULL,
  grace_days      INT UNSIGNED NOT NULL DEFAULT 5,
  created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_sites_site_id (site_id),
  KEY idx_sites_status_expiry (status, expiry_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS licensed_domains (
  id        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  site_id   VARCHAR(64) NOT NULL,
  domain    VARCHAR(190) NOT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_ld_domain (domain),
  KEY idx_ld_site (site_id, is_active)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Each site has a secret license_key (store ONLY hash here)
CREATE TABLE IF NOT EXISTS site_credentials (
  site_id          VARCHAR(64) NOT NULL,
  license_key_hash CHAR(64) NOT NULL,   -- SHA-256
  created_at       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (site_id),
  UNIQUE KEY uk_sc_hash (license_key_hash)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Issued tokens log (for auditing / revocation strategy)
CREATE TABLE IF NOT EXISTS license_tokens_issued (
  id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  site_id      VARCHAR(64) NOT NULL,
  issued_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  expires_at   DATETIME NOT NULL,
  status_in_token VARCHAR(20) NOT NULL, -- active|suspended|terminated
  token_kid    VARCHAR(64) NULL,        -- key id
  token_hash   CHAR(64) NOT NULL,       -- SHA-256 of token for trace
  meta_json    LONGTEXT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uk_lti_token_hash (token_hash),
  KEY idx_lti_site_time (site_id, issued_at),
  KEY idx_lti_expires (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Heartbeats from client sites (monitoring)
CREATE TABLE IF NOT EXISTS site_heartbeats (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  site_id     VARCHAR(64) NOT NULL,
  domain      VARCHAR(190) NOT NULL,
  ip          VARBINARY(16) NULL,
  user_agent  VARCHAR(255) NULL,
  app_version VARCHAR(32) NULL,
  last_seen_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  payload_json LONGTEXT NULL,
  PRIMARY KEY (id),
  KEY idx_hb_site_time (site_id, last_seen_at),
  KEY idx_hb_domain_time (domain, last_seen_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Authority audit logs
CREATE TABLE IF NOT EXISTS authority_audit_logs (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  admin_id      BIGINT UNSIGNED NULL,
  action        VARCHAR(80) NOT NULL,   -- license.set-status, domain.add, etc.
  site_id       VARCHAR(64) NULL,
  success       TINYINT(1) NOT NULL DEFAULT 1,
  ip            VARBINARY(16) NULL,
  user_agent    VARCHAR(255) NULL,
  meta_json     LONGTEXT NULL,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_aal_time (created_at),
  KEY idx_aal_site (site_id, created_at),
  CONSTRAINT fk_aal_admin
    FOREIGN KEY (admin_id) REFERENCES authority_admins(id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ========================================================================
-- 3) RECOMMENDED MINIMUM MySQL USER GRANTS (CLIENT DB USER)
-- ========================================================================
-- Create a dedicated DB user per environment; DO NOT use root.
-- Replace: tachy_cms, tachy_user, strong_password, host restrictions.

-- Example (client website):
-- CREATE USER 'tachy_user'@'localhost' IDENTIFIED BY 'strong_password';
-- GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, REFERENCES
-- ON tachy_cms.* TO 'tachy_user'@'localhost';
-- FLUSH PRIVILEGES;

-- For production hardening: remove CREATE/ALTER after installation if you won’t run migrations
-- and run migrations with a separate deploy user.

-- ========================================================================
-- END
-- ======================================================================== */
```
