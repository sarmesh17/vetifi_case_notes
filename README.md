# Case Notes Assistant

A vet types a quick note ("dog 3 yrs vomiting since 2 days, not eating"). A mock AI streams a reply word by word, then turns it into a case card and asks for what is missing.

All AI text is dummy text from a fake service inside the app. There are no API keys, medicine names, doses or medical advice.

## Run it

```bash
flutter pub get
flutter run          # Android / iOS (also runs on Windows desktop)
flutter test         # 26 tests
```

**Debug menu** (bug icon, top right):
- **Next reply: normal / network error / broken JSON.** Forces the outcome of the next request so each case is easy to show. Without it, outcomes are random.
- **Load 1,000 old messages.** Adds 1,000 messages to the open chat.

## How it's built

```
lib/
  services/mock_ai_service.dart   fake streaming model + keyword note reader
  services/reply_parser.dart      splits reply into text + JSON, never throws
  models/                         CaseCard, ChatMessage, ChatSummary
  data/                           ChatRepository interface + SQLite version
  state/chat_controller.dart      send / stop / retry / debug seeding
  ui/                             chat screen, history screen, bubbles, case card
```

**Mock service.** `streamReply()` is an `async*` generator. It waits about 600 ms of "thinking" time, then yields 1–2 words every 30–150 ms. Each request rolls a random outcome: about 20% throw a `NetworkException` partway through, about 20% end with broken JSON (either cut off midway or almost-JSON with single quotes and a trailing comma), and the rest are normal. It reads species, age, signs, duration, weight and vaccination from the vet's notes with simple keyword rules. A follow-up like "weight 12 kg" fills in the same case. A note that names a different species starts a new case.

**Parsing.** The reply ends with a fenced JSON block. `ReplyParser` splits the text from the JSON and runs `jsonDecode` and a shape check inside a `try`. It returns `ok`, `broken` or `none` and never throws. Broken JSON shows the plain reply plus a "couldn't read the case details" note. During streaming only the text part is shown, so raw JSON never flashes on screen ("Preparing case card…" shows instead).

**Stop.** Stop cancels the `StreamSubscription`, which ends the generator. A request id counter is also bumped, and every stream callback checks it, so a late chunk can't update the screen after Stop. The text received so far is saved as a "stopped" message. A widget test checks that the controller sends zero updates in the 10 seconds after Stop.

**Retry.** A failed reply is saved with status `failed` and shows a Retry button. Retry deletes it and asks again with the same notes.

**Missing chips.** Each item in `missing` is an `ActionChip` with a question ("What is the weight?"). Tapping it puts `Weight: ` in the input box with the cursor at the end, so the vet only types the answer.

**History.** Stored with `sqflite` in two tables, `chats` and `messages`, with an index on `(chat_id, created_at)`. The history screen lists chats newest first, with search (debounced, `LIKE` on chat titles and message text) and swipe to delete.

**Long chats.** The list is a `ListView.builder` with `reverse: true`. Only on-screen rows are built, and the newest message stays at the bottom without any scroll-to-end code. Each message parses its JSON once (`late final`), not on every rebuild. The 1,000 messages are inserted in a single batch transaction.

## Decisions

- **State management: Provider + ChangeNotifier.** The app has one piece of changing state, the open chat and its stream. A `ChangeNotifier` covers that with no extra concepts. All the stream and database logic lives in `ChatController`, so the widgets only read fields and call methods. Swapping in Riverpod or Bloc later would touch only that class and the `main.dart` wiring.
- **The repository is an interface.** Widget tests use an in-memory version. The SQLite version has its own tests with `sqflite_common_ffi`, including one that closes and reopens the database file (the app-restart case).
- **Replies are saved once, when they finish** (done, stopped or failed), not on every chunk.
- **sqflite over Hive or shared_preferences**, because search across 1,000+ messages is a plain SQL query.

## Tests

- `reply_parser_test`: good JSON, broken JSON, half-finished JSON, wrong shape, no fence, no JSON.
- `mock_ai_service_test`: chunking, forced outcomes, the ~1-in-5 rates over 300 runs, follow-ups, answers typed after tapping a missing chip, and species change.
- `sqflite_chat_repository_test`: save/load, search, bulk insert, delete, data still there after reopening.
- `chat_screen_test` (widget tests): Stop really stops, case card + missing chip fills the input, network error + Retry, broken JSON shows a note without crashing, New chat mid-reply keeps the half reply in the old chat, 1,000 messages load and scroll to the oldest.

## With more time

- Load long chats in pages from SQLite instead of all at once.
- Use SQLite FTS5 for search, and show the matching snippet in history.
- Save the partial reply while streaming, so an app kill mid-reply keeps it.
- Use a real model behind the same `streamReply()` interface, asking it for structured output.
- An integration test on a device for the restart flow, plus golden tests for the bubbles.

## AI tools used

- **Claude Code (Claude Opus).** I used it as a pair programmer to write most of the code and tests from the brief, to debug failing tests, and to draft this README. I went through every file and can explain and change any part of it.
