/// 錄音暫存檔的存取。網頁沒有檔案系統，由條件匯入換成空實作。
library;

export 'recording_file_io.dart' if (dart.library.js_interop) 'recording_file_web.dart';
