const Message = require('../models/Message');
const pool = require('../db');
const logger = require('../utils/logger');
const { getIO, isActivelyViewingChat } = require('../socket/socketHandler');
const { selectPushRecipients } = require('../socket/socketUtils');
const { sendPushNotification } = require('../socket/socketService');
const asyncHandler = require('../utils/asyncHandler');
const { SOCKET_EVENTS } = require('../config/constants');
const Chat = require('../models/Chat');

async function deliverMessage({
  chatId,
  senderId,
  timeCreate,
  fields,
  content = '',
  attachments = null,
  notification,
}) {
  const io = getIO();

  const room = Number(chatId);
  if (!Number.isInteger(room) || room <= 0) {
    const error = new Error('Некорректный chat_id');
    error.statusCode = 400;
    throw error;
  }
  const access = await Chat.checkAccess(room, senderId);
  if (!access) {
    const error = new Error('Чат недоступен');
    error.statusCode = 403;
    throw error;
  }

  const parsedTime = Number(timeCreate);
  const safeTime =
    Number.isInteger(parsedTime) && parsedTime > 0 ? parsedTime : Date.now();

  const message = await Message.add({
    chat_id: room,
    sender_id: senderId,
    content,
    source_user_id: null,
    time_create: safeTime,
    ...fields,
  });

  if (attachments && attachments.length > 0) {
    await Message.addAttachments(message.id, attachments);
    message.attachments = attachments;
  } else {
    message.attachments = [];
  }

  message.reactions = [];

  const senderRes = await pool.query(
    `SELECT u.id, COALESCE(ui.nick_name, u.login) AS name, ui.avatar_url
        FROM users u LEFT JOIN user_info ui ON ui.user_id = u.id
      WHERE u.id = $1`,
    [senderId]
  );

  message.sender = senderRes.rows[0];

  io.to(room.toString()).emit(SOCKET_EVENTS.MESSAGE_ADDED, message);

  const participants = await pool.query(
    'SELECT user_id, is_muted FROM user_chats WHERE chat_id = $1 AND user_id != $2',
    [room, senderId]
  );

  const viewers = new Set();
  for (const participant of participants.rows) {
    if (await isActivelyViewingChat(participant.user_id, room.toString())) {
      viewers.add(participant.user_id);
    }
  }

  const pushes = selectPushRecipients(participants.rows, viewers)
    .map((participant) =>
      sendPushNotification(
        participant.user_id,
        room,
        message.sender?.name || notification.senderName || 'Orbita',
        notification.body,
        notification.imageUrl ?? null
      ).catch((error) =>
        logger.error('Push failed', { error: error.message, userId: participant.user_id })
      )
    );

  await Promise.allSettled(pushes);

  return message;
}

const requireFile = (req) => {
  if (!req.file) {
    const error = new Error('Файл не загружен');
    error.statusCode = 400;
    throw error;
  }
};

exports.sendImage = asyncHandler(async (req, res) => {
  requireFile(req);
  const { chatId } = req.params;
  const senderId = req.userId;
  const imageUrl = `/uploads/messages/images/${req.file.filename}`;

  const message = await deliverMessage({
    chatId,
    senderId,
    timeCreate: req.body.time_create,
    fields: { image_url: imageUrl },
    notification: { senderName: 'Инкогнито', body: '[Фотография]', imageUrl },
  });

  res.status(201).json(message);
});

/**
 * Альбом: до пяти фотографий в одном сообщении.
 * `image_url` дублирует первое фото — для сборок, которые ещё не знают
 * про `attachments`.
 */
exports.sendImages = asyncHandler(async (req, res) => {
  const files = Array.isArray(req.files) ? req.files : [];
  if (files.length === 0) {
    const error = new Error('Не выбрано ни одной фотографии');
    error.statusCode = 400;
    throw error;
  }

  const { chatId } = req.params;
  const senderId = req.userId;
  const caption = typeof req.body.content === 'string' ? req.body.content : '';
  const isEncrypted =
    req.body.is_encrypted === 'true' || req.body.is_encrypted === true;

  const attachments = files.map((file, index) => ({
    kind: 'image',
    url: `/uploads/messages/images/${file.filename}`,
    size: file.size,
    position: index,
  }));

  const message = await deliverMessage({
    chatId,
    senderId,
    timeCreate: req.body.time_create,
    content: caption,
    fields: {
      image_url: attachments[0].url,
      is_encrypted: isEncrypted,
    },
    attachments,
    notification: {
      senderName: 'Инкогнито',
      body:
        attachments.length > 1
          ? `[Фото] ${attachments.length}`
          : '[Фотография]',
      imageUrl: attachments[0].url,
    },
  });

  res.status(201).json(message);
});

exports.sendFile = asyncHandler(async (req, res) => {
  requireFile(req);
  const { chatId } = req.params;
  const senderId = req.userId;
  const fileUrl = `/uploads/messages/files/${req.file.filename}`;
  const fileName = req.body.file_name || req.file.originalname;

  const message = await deliverMessage({
    chatId,
    senderId,
    timeCreate: req.body.time_create,
    fields: { file_url: fileUrl, file_name: fileName, file_size: req.file.size },
    notification: { senderName: 'Инкогнито', body: `[Файл] ${fileName}` },
  });

  res.status(201).json(message);
});

exports.sendVoice = asyncHandler(async (req, res) => {
  requireFile(req);
  const { chatId } = req.params;
  const senderId = req.userId;
  const voiceUrl = `/uploads/messages/voices/${req.file.filename}`;
  const duration = parseInt(req.body.duration, 10) || 0;

  const message = await deliverMessage({
    chatId,
    senderId,
    timeCreate: req.body.time_create,
    fields: { voice_url: voiceUrl, voice_duration: duration },
    notification: { senderName: 'Инкогнито', body: '[Голосовое сообщение]' },
  });

  res.status(201).json(message);
});