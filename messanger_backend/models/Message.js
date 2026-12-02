const pool = require('../db');
const Reaction = require('./Reaction');

const Message = {
  add: async ({ chat_id, sender_id, content, reply_msg_id, source_user_id, time_create, is_encrypted = false, is_system = false, image_url, file_url, file_name, file_size, voice_url, voice_duration }) => {
    const query = 'INSERT INTO messages (chat_id, sender_id, content, reply_to_message_id, source_user_id, time_create, image_url, file_url, file_name, file_size, voice_url, voice_duration, is_encrypted, is_system) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14) RETURNING *';
    const result = await pool.query(query, [chat_id, sender_id, content, reply_msg_id, source_user_id, time_create, image_url, file_url, file_name, file_size, voice_url, voice_duration, !!is_encrypted, !!is_system]);
    return result.rows[0];
  },

  update: async ({ message_id, content }) => {
    const query = 'UPDATE messages SET content = $2, is_edited = TRUE WHERE id = $1 RETURNING *';
    const result = await pool.query(query, [message_id, content]);
    return result.rows[0];
  },

  delete: async({ message_id, user_id }) => {
    // Автор удаляет сообщение для всех — строка удаляется сразу.
    if (!user_id) {
      const deleted = await pool.query('DELETE FROM messages WHERE id = $1 RETURNING *', [message_id]);
      return deleted.rows[0] || null;
    }

    // «Удалить у себя»: отмечаем один раз. Повторное нажатие не должно
    // физически удалять сообщение у собеседника и трогать его файлы.
    const marked = await pool.query(
      `UPDATE messages SET del_for_user_id = $2
        WHERE id = $1 AND del_for_user_id IS NULL
        RETURNING id`,
      [message_id, user_id]
    );
    if (marked.rowCount > 0) return null;

    const existing = await pool.query(
      'SELECT del_for_user_id FROM messages WHERE id = $1',
      [message_id]
    );
    if (existing.rowCount === 0) return null;

    const deletedFor = existing.rows[0].del_for_user_id;
    if (deletedFor != null && Number(deletedFor) === Number(user_id)) {
      return null;
    }

    // Сообщение скрыли оба участника — удаляем физически (и файлы заодно).
    const deleted = await pool.query(
      'DELETE FROM messages WHERE id = $1 RETURNING *',
      [message_id]
    );
    return deleted.rows[0] || null;
  },

  read: async({ chat_id, user_id }) => {
    const result = await pool.query(
      'UPDATE messages SET status = $1 WHERE chat_id = $2 AND sender_id != $3 AND status != $1',
      ['read', chat_id, user_id]
    );
    return result.rowCount > 0;
  },

  getByChatId: async (chatId, myId, limit, offset) => {
    const result = await pool.query(
      `SELECT m.*, false as is_selected,
        CASE WHEN m.source_user_id IS NOT NULL THEN
          json_build_object(
            'id', m.source_user_id,
            'name', COALESCE(ui.nick_name, u.login),
            'avatar_url', ui.avatar_url
          )
        END AS forward,
        CASE WHEN m.sender_id IS NOT NULL THEN
          json_build_object(
            'id', m.sender_id,
            'name', COALESCE(ui1.nick_name, u1.login),
            'avatar_url', ui1.avatar_url
          )
        END AS sender,
        CASE WHEN m.reply_to_message_id IS NOT NULL THEN
          json_build_object(
            'id', mr.id,
            'sender', json_build_object(
              'id', mr.sender_id,
              'name', COALESCE(ui2.nick_name, u2.login),
              'avatar_url', ui2.avatar_url
            ),
            'content', mr.content,
            'image_url', mr.image_url
          )
        END AS reply
        FROM messages m
        LEFT JOIN users u ON m.source_user_id = u.id 
        LEFT JOIN user_info ui ON u.id = ui.user_id
        LEFT JOIN users u1 ON m.sender_id = u1.id 
        LEFT JOIN user_info ui1 ON u1.id = ui1.user_id
        LEFT JOIN messages mr ON m.reply_to_message_id = mr.id
                              AND mr.chat_id = m.chat_id
        LEFT JOIN users u2 ON mr.sender_id = u2.id 
        LEFT JOIN user_info ui2 ON u2.id = ui2.user_id
       WHERE m.chat_id = $1
         AND (m.del_for_user_id IS NULL OR m.del_for_user_id != $2)
       ORDER BY m.time_create DESC, m.id DESC 
       LIMIT $3 OFFSET $4`,
      [chatId, myId, limit, offset]
    );
    const messages = [...result.rows].reverse();
    const hasMore = result.rows.length === limit;

    // Реакции подтягиваем одним запросом на всю страницу, а не по сообщению.
    const reactions = await Reaction.forMessages(messages.map((m) => m.id));
    for (const message of messages) {
      message.reactions = reactions.get(Number(message.id)) ?? [];
    }

    // Вложения альбомов — так же, одним запросом на страницу.
    const attachments = await Message.attachmentsForMessages(
      messages.map((m) => m.id)
    );
    for (const message of messages) {
      message.attachments = attachments.get(Number(message.id)) ?? [];
    }

    return { messages, hasMore };
  },

  /** Вложения альбома: несколько фотографий в одном сообщении. */
  addAttachments: async (messageId, attachments) => {
    if (!Array.isArray(attachments) || attachments.length === 0) return;

    const values = [];
    const params = [];
    attachments.forEach((att, index) => {
      const base = index * 7;
      values.push(
        `($${base + 1}, $${base + 2}, $${base + 3}, $${base + 4}, $${base + 5}, $${base + 6}, $${base + 7})`
      );
      params.push(
        messageId,
        att.kind || 'image',
        att.url,
        att.width ?? null,
        att.height ?? null,
        att.size ?? null,
        att.position ?? index
      );
    });

    await pool.query(
      `INSERT INTO message_attachments (message_id, kind, url, width, height, size, position)
       VALUES ${values.join(', ')}`,
      params
    );
  },

  /** Вложения для набора сообщений — одним запросом на страницу истории. */
  attachmentsForMessages: async (messageIds) => {
    const map = new Map();
    const ids = [...new Set(messageIds.map(Number).filter(Number.isInteger))];
    if (ids.length === 0) return map;

    const result = await pool.query(
      `SELECT message_id, kind, url, width, height, size, position
         FROM message_attachments
        WHERE message_id = ANY($1::bigint[])
        ORDER BY message_id, position`,
      [ids]
    );

    for (const row of result.rows) {
      const messageId = Number(row.message_id);
      if (!map.has(messageId)) map.set(messageId, []);
      map.get(messageId).push({
        kind: row.kind,
        url: row.url,
        width: row.width,
        height: row.height,
        size: row.size === null ? null : Number(row.size),
        position: row.position,
      });
    }
    return map;
  },

  checkMedia: async (mediaUrls) => {
    const urls = [...mediaUrls.image || [], ...mediaUrls.file || [], ...mediaUrls.voice || []];
    const result = await pool.query(
      `SELECT DISTINCT image_url AS url FROM messages WHERE image_url = ANY($1::text[])
      UNION
      SELECT DISTINCT file_url  AS url FROM messages WHERE file_url  = ANY($2::text[])
      UNION
      SELECT DISTINCT voice_url AS url FROM messages WHERE voice_url = ANY($3::text[])
      UNION
      SELECT DISTINCT url AS url FROM message_attachments WHERE url = ANY($1::text[])`,
      [mediaUrls.image, mediaUrls.file, mediaUrls.voice]
    );

    const stillReferenced = new Set(result.rows.map(r => r.url));
    return urls.filter(url => !stillReferenced.has(url));
  }
};

module.exports = Message;