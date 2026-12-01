-- Вложения сообщения: несколько изображений в одном сообщении (альбом).
--
-- Старое поле messages.image_url остаётся ради совместимости со сборками,
-- которые ещё не умеют читать attachments: там хранится первое вложение.
-- Порядок задаётся position, уникальность (message_id, position) защищает
-- от дублей при повторной отправке.

CREATE TABLE IF NOT EXISTS message_attachments (
  id         BIGSERIAL PRIMARY KEY,
  message_id BIGINT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  kind       VARCHAR(16) NOT NULL DEFAULT 'image',  -- 'image' | 'file' | 'voice'
  url        TEXT NOT NULL,
  width      INTEGER,
  height     INTEGER,
  size       BIGINT,
  position   INTEGER NOT NULL DEFAULT 0,
  UNIQUE (message_id, position)
);

CREATE INDEX IF NOT EXISTS idx_attachments_message
  ON message_attachments (message_id, position);
