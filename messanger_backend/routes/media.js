const express = require('express');
const router = express.Router();
const { sendImage, sendImages, sendFile, sendVoice } = require('../controllers/mediaController');
const { uploadImage, uploadImages, uploadFile, uploadVoice } = require('../middleware/upload');
const requireChatAccess = require('../middleware/requireChatAccess');

router.post('/:chatId/image', requireChatAccess, uploadImage.single('image'), sendImage);
// Альбом: до пяти фотографий одним сообщением.
router.post('/:chatId/images', requireChatAccess, uploadImages.array('images', 5), sendImages);
router.post('/:chatId/file', requireChatAccess, uploadFile.single('file'), sendFile);
router.post('/:chatId/voice', requireChatAccess, uploadVoice.single('voice'), sendVoice);

module.exports = router;
