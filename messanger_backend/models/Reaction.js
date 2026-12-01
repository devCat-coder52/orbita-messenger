const pool = require('../db');
const { REACTION_EMOJIS } = require('../config/constants');

/**
 * Реакции на сообщения.
 *
 * Одна реакция на пользователя: уникальность держит первичный ключ
 * (message_id, user_id), а смена эмодзи — это UPSERT, а не вторая строка.
 * «Моя» реакция на клиенте вычисляется по списку user_ids, а не приходит
 * с сервера: одна и та же рассылка уходит всем участникам чата.
 */
const Reaction = {
  isAllowed: (emoji) => REACTION_EMOJIS.includes(emoji),

  set: async (messageId, userId, emoji) => {
    await pool.query(
      `INSERT INTO message_reactions (message_id, user_id, emoji)
       VALUES ($1, $2, $3)
       ON CONFLICT (message_id, user_id)
       DO UPDATE SET emoji = EXCLUDED.emoji, created_at = NOW()`,
      [messageId, userId, emoji]
    );
  },

  remove: async (messageId, userId) => {
    await pool.query(
      'DELETE FROM message_reactions WHERE message_id = $1 AND user_id = $2',
      [messageId, userId]
    );
  },

  /**
   * Реакции для набора сообщений.
   * @returns {Promise<Map<number, Array<{emoji, count, user_ids, users}>>>}
   */
  forMessages: async (messageIds) => {
    const map = new Map();
    const ids = [...new Set(messageIds.map(Number).filter(Number.isInteger))];
    if (ids.length === 0) return map;

    const result = await pool.query(
      `SELECT r.message_id,
              r.emoji,
              r.user_id,
              COALESCE(ui.nick_name, u.login) AS name,
              ui.avatar_url,
              r.created_at
         FROM message_reactions r
         JOIN users u ON u.id = r.user_id
         LEFT JOIN user_info ui ON ui.user_id = u.id
        WHERE r.message_id = ANY($1::bigint[])
        ORDER BY r.created_at, r.user_id`,
      [ids]
    );

    const byEmoji = new Map();
    for (const row of result.rows) {
      const messageId = Number(row.message_id);
      if (!byEmoji.has(messageId)) byEmoji.set(messageId, new Map());

      const emojis = byEmoji.get(messageId);
      const entry = emojis.get(row.emoji) ?? {
        emoji: row.emoji,
        count: 0,
        user_ids: [],
        users: [],
      };
      entry.count += 1;
      entry.user_ids.push(Number(row.user_id));
      entry.users.push({
        id: Number(row.user_id),
        name: row.name,
        avatar_url: row.avatar_url ?? null,
      });
      emojis.set(row.emoji, entry);
    }

    for (const [messageId, emojis] of byEmoji) {
      map.set(messageId, [...emojis.values()]);
    }
    return map;
  },

  /** Реакции одного сообщения — для рассылки после изменения. */
  forMessage: async (messageId) => {
    const map = await Reaction.forMessages([messageId]);
    return map.get(Number(messageId)) ?? [];
  },
};

module.exports = Reaction;
