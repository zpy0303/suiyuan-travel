-- ============================================================================
-- 随缘旅行 · 数据库结构（MySQL 8.4）
-- 只创建/操作 suiyuan_travel 库，不会触碰服务器上已有的业务库。
-- 全部语句可重复执行；由 scripts/init-db.js 调用。
-- ============================================================================
CREATE DATABASE IF NOT EXISTS suiyuan_travel
  DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE suiyuan_travel;

-- 用户：匿名设备即可使用，后续可绑定手机号
CREATE TABLE IF NOT EXISTS users (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  -- 游客模式用设备号建号；注册账号后 device_id 可为空
  device_id     VARCHAR(64)  NULL UNIQUE COMMENT '设备唯一标识（游客）',
  phone         VARCHAR(20)  NULL UNIQUE COMMENT '手机号账号（明文存储，展示时脱敏）',
  username      VARCHAR(32)  NULL UNIQUE COMMENT '自定义账号名',
  password_hash VARCHAR(255) NULL COMMENT 'scrypt$N$r$p$salt$hash',
  phone_verified TINYINT(1)  NOT NULL DEFAULT 0 COMMENT '手机号是否已通过短信验证',
  nickname      VARCHAR(32)  NOT NULL DEFAULT '随缘旅人',
  bio           VARCHAR(120) NOT NULL DEFAULT '' COMMENT '个性签名',
  avatar_color  VARCHAR(16)  NOT NULL DEFAULT '#5B8F72',
  status        ENUM('active','banned') NOT NULL DEFAULT 'active',
  reputation    INT          NOT NULL DEFAULT 100 COMMENT '信誉分，影响反作弊与投票权重',
  created_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_login_at DATETIME     NULL,
  last_seen_at  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 点位：景点 / 露营地 / 床车休息地，可来自自有录入或高德 POI 同步
CREATE TABLE IF NOT EXISTS spots (
  id            VARCHAR(64)  NOT NULL PRIMARY KEY,
  name          VARCHAR(128) NOT NULL,
  type          ENUM('sight','camp','van') NOT NULL,
  latitude      DECIMAL(10,6) NOT NULL,
  longitude     DECIMAL(10,6) NOT NULL,
  address       VARCHAR(255) NOT NULL DEFAULT '',
  is_free       TINYINT(1)   NOT NULL DEFAULT 1,
  price_label   VARCHAR(64)  NOT NULL DEFAULT '免费',
  open_time     VARCHAR(64)  NOT NULL DEFAULT '以现场公示为准',
  description   TEXT,
  tip           TEXT,
  image_url     VARCHAR(512) NOT NULL DEFAULT '',
  gallery       JSON,
  tags          JSON,
  facilities    JSON,
  is_overnight  TINYINT(1)   NULL COMMENT 'NULL=景点不适用',
  rating        DECIMAL(2,1) NOT NULL DEFAULT 4.5,
  rating_count  INT UNSIGNED NOT NULL DEFAULT 0,
  amap_poi_id   VARCHAR(64)  NULL,
  source        VARCHAR(24)  NOT NULL DEFAULT 'manual',
  created_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX idx_geo (latitude, longitude),
  INDEX idx_type_rating (type, rating),
  INDEX idx_amap (amap_poi_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 实时车位：高德不提供，由场地方 IoT / 运营 / 众包上报维护
CREATE TABLE IF NOT EXISTS parking_status (
  spot_id     VARCHAR(64) NOT NULL PRIMARY KEY,
  available   INT NOT NULL DEFAULT 0,
  total       INT NOT NULL DEFAULT 0,
  source      ENUM('iot','operator','crowd','mock') NOT NULL DEFAULT 'operator',
  updated_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_parking_spot FOREIGN KEY (spot_id) REFERENCES spots(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 车位变更流水（用于回溯与反作弊）
CREATE TABLE IF NOT EXISTS parking_reports (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  spot_id     VARCHAR(64) NOT NULL,
  user_id     BIGINT UNSIGNED NULL,
  available   INT NOT NULL,
  source      VARCHAR(24) NOT NULL DEFAULT 'crowd',
  created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_spot_time (spot_id, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 打卡凭证：服务端围栏校验通过后才有记录，是评价的唯一依据
CREATE TABLE IF NOT EXISTS checkins (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  proof_code     VARCHAR(32) NOT NULL UNIQUE,
  user_id        BIGINT UNSIGNED NOT NULL,
  spot_id        VARCHAR(64)  NOT NULL,
  checkin_date   DATE         NOT NULL,
  latitude       DECIMAL(10,6) NOT NULL,
  longitude      DECIMAL(10,6) NOT NULL,
  accuracy       DECIMAL(6,1) NOT NULL,
  distance_m     DECIMAL(8,1) NOT NULL,
  location_time  VARCHAR(32)  NOT NULL DEFAULT '',
  location_type  VARCHAR(16)  NOT NULL DEFAULT '',
  client_ip      VARCHAR(64)  NOT NULL DEFAULT '',
  risk_flags     JSON,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uk_user_spot_day (user_id, spot_id, checkin_date),
  INDEX idx_spot_time (spot_id, created_at),
  CONSTRAINT fk_checkin_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_checkin_spot FOREIGN KEY (spot_id) REFERENCES spots(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 评价：五星制，必须绑定打卡凭证
CREATE TABLE IF NOT EXISTS reviews (
  id           BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  spot_id      VARCHAR(64)  NOT NULL,
  user_id      BIGINT UNSIGNED NOT NULL,
  checkin_id   BIGINT UNSIGNED NOT NULL,
  stars        TINYINT NOT NULL,
  content      VARCHAR(500) NOT NULL,
  photos       JSON,
  likes        INT UNSIGNED NOT NULL DEFAULT 0,
  dislikes     INT UNSIGNED NOT NULL DEFAULT 0,
  hidden       TINYINT(1)   NOT NULL DEFAULT 0 COMMENT '多人反馈不实后自动折叠',
  hidden_at    DATETIME NULL,
  hide_reason  VARCHAR(64) NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uk_checkin (checkin_id),
  INDEX idx_spot_visible (spot_id, hidden, created_at),
  INDEX idx_hidden (hidden, dislikes),
  CONSTRAINT chk_stars CHECK (stars BETWEEN 1 AND 5),
  CONSTRAINT fk_review_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_review_spot FOREIGN KEY (spot_id) REFERENCES spots(id) ON DELETE CASCADE,
  CONSTRAINT fk_review_checkin FOREIGN KEY (checkin_id) REFERENCES checkins(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 赞 / 踩：一个用户对一条评价只能投一次，可撤回或改投
CREATE TABLE IF NOT EXISTS review_votes (
  review_id   BIGINT UNSIGNED NOT NULL,
  user_id     BIGINT UNSIGNED NOT NULL,
  vote        ENUM('up','down') NOT NULL,
  created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (review_id, user_id),
  INDEX idx_review_vote (review_id, vote),
  CONSTRAINT fk_vote_review FOREIGN KEY (review_id) REFERENCES reviews(id) ON DELETE CASCADE,
  CONSTRAINT fk_vote_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 自动隐藏审计：便于作者申诉与后台复核
CREATE TABLE IF NOT EXISTS review_hide_events (
  id                 BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  review_id          BIGINT UNSIGNED NOT NULL,
  trigger_dislikes   INT UNSIGNED NOT NULL,
  likes_at_trigger   INT UNSIGNED NOT NULL,
  action             ENUM('hide','restore','appeal') NOT NULL,
  created_at         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_review (review_id, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 收藏
CREATE TABLE IF NOT EXISTS favorites (
  user_id     BIGINT UNSIGNED NOT NULL,
  spot_id     VARCHAR(64) NOT NULL,
  created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id, spot_id),
  CONSTRAINT fk_fav_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_fav_spot FOREIGN KEY (spot_id) REFERENCES spots(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 评分分布视图：详情页五星占比从真实评价统计，不再用前端估算
CREATE OR REPLACE VIEW v_rating_distribution AS
SELECT
  spot_id,
  COUNT(*) AS total,
  SUM(stars = 5) AS s5,
  SUM(stars = 4) AS s4,
  SUM(stars = 3) AS s3,
  SUM(stars = 2) AS s2,
  SUM(stars = 1) AS s1,
  ROUND(AVG(stars), 1) AS avg_rating
FROM reviews
WHERE hidden = 0
GROUP BY spot_id;
