-- Реакции на сообщения: одна реакция на пользователя.
--
-- PRIMARY KEY (message_id, user_id) гарантирует это на уровне базы:
-- смена эмодзи — это UPSERT, а не вторая строка. Реакции не шифруются:
-- сервер видит, кто и на что отреагировал, как и обычные метаданные сообщения.

CREATE TABLE IF NOT EXISTS message_reactions (
  message_id BIGINT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  user_id    BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  emoji      VARCHAR(16) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (message_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_reactions_message
  ON message_reactions (message_id);
