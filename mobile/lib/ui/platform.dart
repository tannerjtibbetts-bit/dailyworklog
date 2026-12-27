// Which kind of device the app is running on: the phone apps (Android, iPhone) or the computer apps (Windows,
// Mac). The computer version has the same screens; things a computer can't do (camera, texting, reading text
// in photos, the phone's calendar) are swapped for what it can (picking a picture file, copying the text).
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Set in tests to try the computer version's behaviour.
@visibleForTesting
bool? debugDesktop;

/// True in the Windows and Mac versions (and Linux).
bool get isDesktop =>
    debugDesktop ??
    (!kIsWeb &&
        !Platform.environment.containsKey('FLUTTER_TEST') &&
        (Platform.isWindows || Platform.isMacOS || Platform.isLinux));

/// "computer" or "phone", for messages like "Save to computer".
String get deviceWord => isDesktop ? 'computer' : 'phone';

/// What the computer version says when it can't read the text in a picture.
const noComputerOcr =
    "Couldn't read the text in that picture on this computer. Type it in instead, or try it in the phone app.";
