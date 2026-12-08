// Nhận thông báo đẩy khi tab Gia Ký đang đóng hoặc ẩn (bản web).
// Phiên bản SDK theo firebase_core_web đang dùng (supportedFirebaseJsSdkVersion).
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js');

// Cấu hình web công khai của dự án gia-ky (giống lib/firebase_options.dart).
firebase.initializeApp({
  apiKey: 'AIzaSyBi4OrV8s23sYUBDB9-8reJyUY-0lS8IaU',
  appId: '1:1008634321046:web:d0acf96f6175eec42c8ab7',
  messagingSenderId: '1008634321046',
  projectId: 'gia-ky',
  authDomain: 'gia-ky.firebaseapp.com',
  storageBucket: 'gia-ky.firebasestorage.app',
});

// Tin có phần "notification" được thư viện tự hiện; bấm vào thì mở theo
// webpush.fcmOptions.link máy chủ gửi kèm.
firebase.messaging();
