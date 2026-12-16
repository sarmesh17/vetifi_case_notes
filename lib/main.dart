import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'data/chat_repository.dart';
import 'data/sqflite_chat_repository.dart';
import 'services/mock_ai_service.dart';
import 'state/chat_controller.dart';
import 'ui/chat_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // sqflite works out of the box on Android/iOS. On desktop (handy for quick
  // runs during development) it needs the FFI version.
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final repository = await SqfliteChatRepository.open();
  runApp(CaseNotesApp(repository: repository, ai: MockAiService()));
}

class CaseNotesApp extends StatelessWidget {
  const CaseNotesApp({super.key, required this.repository, required this.ai});

  final ChatRepository repository;
  final MockAiService ai;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ChatRepository>.value(value: repository),
        ChangeNotifierProvider(
          create: (_) => ChatController(repository: repository, ai: ai),
        ),
      ],
      child: MaterialApp(
        title: 'Case Notes',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F7A6D)),
          useMaterial3: true,
        ),
        home: const ChatScreen(),
      ),
    );
  }
}
