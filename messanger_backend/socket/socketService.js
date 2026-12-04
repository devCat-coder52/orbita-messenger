const pool = require('../db');
const logger = require('../utils/logger');
const { getMessaging } = require('firebase-admin/messaging');

/**
 * Отправка push-уведомления пользователю.
 *
 * Уведомление содержит только текст: картинки в пушах не показываем —
 * они перекрывают текст и грузятся отдельным запросом.
 *
 * @param {number} userId - ID пользователя
 * @param {number} chatId - ID чата
 * @param {string} senderName - Имя отправителя
 * @param {string} body - Короткая подпись: «Новое сообщение», «Изображение» и т.п.
 */

async function sendPushNotification(userId, chatId, senderName, body) {
  try {
    const userResult = await pool.query(
      'SELECT fcm_token FROM users WHERE id = $1',
      [userId]
    );
    const token = userResult.rows[0]?.fcm_token;

    if (!token) {
      logger.debug(`Токен для пользователя ${userId} не найден`);
      return;
    }

    const message = {
      notification: {
        title: senderName,
        body,
      },
      data: {
        chat_id: String(chatId),
        sender_name: senderName,
      },
      token: token,
      android: {
        priority: 'high',
        collapseKey: `chat_${chatId}`,
        notification: {
          tag: `chat_${chatId}`,
        },
      },
      apns: {
        payload: {
          aps: {
            sound: 'default',
            'mutable-content': 1,
            'thread-id': `chat_${chatId}`,
          },
        },
      },
    };

    const response = await getMessaging().send(message);
    logger.debug('Успешно отправлено уведомление', { userId });
  } catch (error) {
    if (isUnregisteredTokenError(error)) {
      await clearFcmToken(userId);
      return;
    }

    logger.error('Ошибка отправки уведомления', {
      error: error.message,
      userId,
    });
  }
}

function isUnregisteredTokenError(error) {
  const code = error?.code || error?.errorInfo?.code || '';
  return (
    code === 'messaging/registration-token-not-registered' ||
    code === 'messaging/invalid-registration-token' ||
    code === 'messaging/invalid-argument'
  );
}

async function clearFcmToken(userId) {
  try {
    await pool.query('UPDATE users SET fcm_token = NULL WHERE id = $1', [userId]);
    logger.warn('FCM-токен устарел и удалён', { userId });
  } catch (error) {
    logger.error('Не удалось очистить FCM-токен', {
      error: error.message,
      userId,
    });
  }
}

module.exports = {
  sendPushNotification,
};
