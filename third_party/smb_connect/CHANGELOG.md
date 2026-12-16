## 0.0.9+fir.1 Fir File Manager fork (modified copy, Apache License 2.0).
 - Vendored from https://github.com/vadia/smb_connect at 0cf9e6c and changed for Fir File Manager.
 - Bounded SMB2 write and read pipelining (up to 4 requests in flight).
 - Changed files: lib/src/connect/impl/base_configuration.dart, lib/src/connect/impl/smb2/smb2_stream_consumer.dart,
   lib/src/connect/smb_connect.dart, lib/src/connect/smb_file_stream.dart, lib/src/connect/smb_random_access_file.dart,
   lib/src/connect/smb_transport.dart, pubspec.yaml.

## 0.0.9 Connect fixes.
 - Check auth while connect;
 
## 0.0.8 Add createFolder & bug fixes.
 - Add createFolder operation.
 - Bug fix. Operation listFiles did not close the folder.
 - minnor bug fixes.

## 0.0.7 Auth bug fix.
 - smb1 auth bug fixes.

## 0.0.6 Auth bug fix.
 - bug fixes "Unable to Determine connectAuth Connection Issues #1".

## 0.0.5 Initial release.
 - Initial package release.
 - Tested work form Smb2/Smb1.
 - Get list of shares.
 - Get list of folders/files.
 - Create empty file.
 - Read/Write stream.
 - Random access file support async.
 - Rename/delete operations.