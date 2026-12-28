import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telybot/src/owner.dart';
import 'package:telybot/src/replies.dart';
import 'package:telybot/src/telybot.dart';

/// The reply check against a stand-in for `/widget/{clientId}/messages`.
///
/// One watcher serves the whole app, so the tests share it; each starts it
/// for a bot of its own, which starts afresh.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test answers every HttpClient request with a 400; this test talks
  // to its own loopback server.
  HttpOverrides.global = null;

  const String chat = '1fe085d4-e386-4200-893c-237e021b2308';
  const String asked = '2026-10-09T15:00:00.000Z';
  const String reply = '2026-10-09T15:54:41.019Z';
  late HttpServer server;
  List<Map<String, String>> rows = <Map<String, String>>[];
  int calls = 0;
  String? lastAfter;
  Duration delay = Duration.zero;

  Uri chatUrl(String clientId) =>
      Uri.parse('http://127.0.0.1:${server.port}/business/chat/$clientId');

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      calls++;
      lastAfter = request.uri.queryParameters['after'];
      final String after = lastAfter ?? '';
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(<String, Object>{
        'messages': rows.where((Map<String, String> r) => r['at']!.compareTo(after) > 0).toList(),
      }));
      await request.response.close();
    });
  });

  tearDownAll(() => server.close(force: true));

  Future<Map<String, Object?>> stored(String clientId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return jsonDecode(prefs.getString('telybot_waits_$clientId')!) as Map<String, Object?>;
  }

  test('a reply while the chat is closed: unread, told once, cleared by the page', () async {
    const String clientId = 'tb_live_98379989acbdf20bd9deaa8f';
    final TelyBotReplies replies = TelyBotReplies.instance;
    int told = 0;
    replies.onReply = () => told++;
    replies.start(chatUrl(clientId), clientId);
    await replies.look(forced: false);
    expect(calls, 0, reason: 'nothing is waited on yet');

    final int now = DateTime.now().millisecondsSinceEpoch;
    replies.onWaits(<Object>[
      <String, Object>{'c': chat, 'at': '', 't': now},
      <String, Object>{'c': 'not-a-chat', 'at': '', 't': now},
      <String, Object>{'c': chat.replaceFirst('1f', '2f'), 'at': '', 't': now - const Duration(days: 15).inMilliseconds},
    ], chatUrl: chatUrl(clientId), fromOnScreen: true);
    rows = <Map<String, String>>[
      <String, String>{'from': 'user', 'at': '2026-10-09T15:54:09.192Z'},
      <String, String>{'from': 'human', 'at': reply},
    ];
    await replies.look(forced: false);
    expect(calls, 1, reason: 'one chat survives the checks: one request');
    expect(replies.unread.value, isTrue);
    expect(told, 1);

    await replies.look(forced: false);
    await replies.look(forced: true);
    expect(calls, 1, reason: 'once a minute; forced, once every 10 seconds');

    expect(((await stored(clientId))['waits']! as List<Object?>).length, 1);

    replies.chatAppeared();
    await pumpEventQueue();
    expect(replies.unread.value, isFalse, reason: 'the chat is showing it');
    await replies.look(forced: true);
    expect(calls, 1, reason: 'no request while a chat is on screen');

    // The chat failed to load, so the page never moved its place.
    replies.chatWentAway();
    await replies.look(forced: false);
    expect(replies.unread.value, isTrue);

    // The page drew it and sent its new place.
    replies.chatAppeared();
    await pumpEventQueue();
    replies.onWaits(<Object>[
      <String, Object>{'c': chat, 'at': reply, 't': now},
    ], chatUrl: chatUrl(clientId), fromOnScreen: true);
    replies.chatWentAway();
    await replies.look(forced: false);
    expect(replies.unread.value, isFalse);
    expect(told, 1, reason: 'told once per reply');
    replies.onReply = null;
  });

  test("a chat out of sight: only a person's reply lights the dot", () async {
    const String clientId = 'tb_live_0123456789abcdef01234567';
    const String order = '2026-10-09T15:30:00.000Z';
    final TelyBotReplies replies = TelyBotReplies.instance;
    int told = 0;
    replies.onReply = () => told++;
    replies.start(chatUrl(clientId), clientId);
    final int now = DateTime.now().millisecondsSinceEpoch;
    List<Object> waitsAt(String at) => <Object>[
          <String, Object>{'c': chat, 'at': at, 't': now},
        ];

    // Asked for a person in a chat on screen, then left it in a tab that is
    // not selected, where the page drew an order's new status.
    replies.onWaits(waitsAt(asked), chatUrl: chatUrl(clientId), fromOnScreen: true);
    rows = <Map<String, String>>[
      <String, String>{'from': 'order', 'at': order},
    ];
    final int before = calls;
    replies.onWaits(waitsAt(order), chatUrl: chatUrl(clientId), fromOnScreen: false);
    await replies.look(forced: false);
    expect(calls, before + 1, reason: 'the page moved on: asked at once, not a minute later');
    expect(lastAfter, asked, reason: "after the customer's place, not the page's");
    expect(replies.unread.value, isFalse, reason: "an order's status is not a reply");
    expect(told, 0);

    // Then a person answered, and the page out of sight drew that too.
    rows.add(<String, String>{'from': 'human', 'at': reply});
    replies.onWaits(waitsAt(reply), chatUrl: chatUrl(clientId), fromOnScreen: false);
    await replies.look(forced: false);
    expect(calls, before + 2);
    expect(replies.unread.value, isTrue, reason: 'drawn where nobody saw it');
    expect(told, 1);
    final Map<String, Object?> wait =
        ((await stored(clientId))['waits']! as List<Object?>).single! as Map<String, Object?>;
    expect(wait['at'], asked, reason: "the customer's place");
    expect(wait['page'], reply, reason: "the page's own, kept for when the chat appears");

    // The same list again: the page did not move, so nothing is asked, and
    // its place is still not the customer's.
    replies.onWaits(waitsAt(reply), chatUrl: chatUrl(clientId), fromOnScreen: false);
    await replies.look(forced: false);
    expect(calls, before + 2);
    expect(told, 1, reason: 'told once per reply');
    expect(replies.unread.value, isTrue, reason: 'a chat out of sight does not make it seen');

    // A chat still open under another bot must not overwrite this one's list.
    replies.onWaits(<Object>[], chatUrl: chatUrl('tb_live_ffffffffffffffff'), fromOnScreen: true);
    await pumpEventQueue();
    expect(replies.unread.value, isTrue, reason: "another bot's list is not this one's");

    // The tab is selected: what the page drew is in front of the customer.
    replies.chatAppeared();
    await pumpEventQueue();
    expect(replies.unread.value, isFalse);
    replies.chatWentAway();
    await pumpEventQueue();
    expect(replies.unread.value, isFalse, reason: 'appearing caught up with the page');
    final Map<String, Object?> seen =
        ((await stored(clientId))['waits']! as List<Object?>).single! as Map<String, Object?>;
    expect(seen['at'], reply);
    replies.onReply = null;
  });

  test('a saved reply: unread at start; a chat appearing clears it at once, not after a slow look', () async {
    const String clientId = 'tb_live_abcdefabcdefabcdefabcdef';
    final TelyBotReplies replies = TelyBotReplies.instance;
    final int now = DateTime.now().millisecondsSinceEpoch;
    // As saved before `page` existed: a reply told about, not yet shown.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'telybot_waits_$clientId',
      jsonEncode(<String, Object>{
        'root': chatUrl(clientId).toString(),
        'waits': <Object>[
          <String, Object>{'c': chat, 'at': asked, 't': now, 'told': reply},
        ],
      }),
    );
    rows = <Map<String, String>>[];
    delay = const Duration(milliseconds: 400);
    final int before = calls;
    replies.start(chatUrl(clientId), clientId);
    await pumpEventQueue();
    expect(replies.unread.value, isTrue, reason: 'loaded from disk');

    // The start's look is waiting on the network.
    replies.chatAppeared();
    await Future<void>.delayed(Duration.zero);
    expect(replies.unread.value, isFalse, reason: 'off at once, not behind the look');

    // A chat that failed to load did not show it: unread again.
    replies.chatWentAway();
    await replies.look(forced: false);
    expect(calls, before + 1);
    expect(replies.unread.value, isTrue);
    delay = Duration.zero;
  });

  // ------------------------------------------------------- whose replies

  /// A token for [sub]; [n] makes another token for the same customer.
  String token(String sub, [int n = 1]) =>
      'eyJhbGciOiJIUzI1NiJ9.${base64Url.encode(utf8.encode('{"sub":"$sub","exp":$n}')).replaceAll('=', '')}.sig';

  /// A chat on screen listed one wait, a person answered, and the chat is
  /// closed: unread.
  Future<void> waitAndReply(TelyBotReplies replies, String clientId) async {
    rows = <Map<String, String>>[
      <String, String>{'from': 'human', 'at': reply},
    ];
    replies.start(chatUrl(clientId), clientId);
    replies.onWaits(<Object>[
      <String, Object>{'c': chat, 'at': asked, 't': DateTime.now().millisecondsSinceEpoch},
    ], chatUrl: chatUrl(clientId), fromOnScreen: true);
    await replies.look(forced: false);
    expect(replies.unread.value, isTrue);
  }

  Future<String?> raw(String clientId) async =>
      (await SharedPreferences.getInstance()).getString('telybot_waits_$clientId');

  Future<void> expectForgotten(TelyBotReplies replies, String clientId) async {
    final int before = calls;
    await pumpEventQueue();
    await replies.look(forced: true);
    expect(calls, before, reason: 'nothing is asked');
    expect(replies.unread.value, isFalse);
    expect(await raw(clientId), isNull);
  }

  test('TelyBot.setUser / clearUser: a fresh token keeps, a sign-out or switch forgets', () async {
    const String clientId = 'tb_live_111111111111111111111111';
    final TelyBotReplies replies = TelyBotReplies.instance;
    TelyBot.setUser(token('a'));
    await waitAndReply(replies, clientId);
    expect((await stored(clientId))['owner'], ownerMark(token('a')));
    expect(await raw(clientId), isNot(contains(token('a'))));

    TelyBot.setUser(token('a', 2));
    await pumpEventQueue();
    expect(replies.unread.value, isTrue, reason: 'the same customer');
    expect(((await stored(clientId))['waits']! as List<Object?>).length, 1);

    TelyBot.clearUser();
    await expectForgotten(replies, clientId);

    // A bot apiece: one watcher looks at most once a minute for a bot.
    const String switched = 'tb_live_555555555555555555555555';
    TelyBot.setUser(token('a'));
    await waitAndReply(replies, switched);
    TelyBot.setUser(token('b'));
    await expectForgotten(replies, switched);

    const String left = 'tb_live_666666666666666666666666';
    await waitAndReply(replies, left);
    TelyBot.setUser(null);
    await expectForgotten(replies, left);
  });

  test('signed out while a look is waiting on the network: nobody is told', () async {
    const String clientId = 'tb_live_222222222222222222222222';
    final TelyBotReplies replies = TelyBotReplies.fresh();
    int told = 0;
    replies.onReply = () => told++;
    final String? a = ownerMark(token('a'));
    replies.userSaid(null, a, signedOut: false);
    rows = <Map<String, String>>[
      <String, String>{'from': 'human', 'at': reply},
    ];
    replies.start(chatUrl(clientId), clientId);
    replies.onWaits(<Object>[
      <String, Object>{'c': chat, 'at': asked, 't': DateTime.now().millisecondsSinceEpoch},
    ], chatUrl: chatUrl(clientId), fromOnScreen: true);
    delay = const Duration(milliseconds: 300);
    final int before = calls;
    final Future<void> look = replies.look(forced: false);
    while (calls == before) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    replies.userSaid(a, null, signedOut: true);
    await look;
    await pumpEventQueue();
    delay = Duration.zero;
    expect(told, 0);
    expect(replies.unread.value, isFalse);
    expect(await raw(clientId), isNull);
  });

  test('after a restart: another customer, or a sign-out, forgets; the same one keeps', () async {
    const String clientId = 'tb_live_333333333333333333333333';
    final String? a = ownerMark(token('a'));
    final String? b = ownerMark(token('b'));
    Future<void> earlier() async {
      final TelyBotReplies replies = TelyBotReplies.fresh();
      replies.userSaid(null, a, signedOut: false);
      await waitAndReply(replies, clientId);
    }

    await earlier();
    TelyBotReplies next = TelyBotReplies.fresh()..start(chatUrl(clientId), clientId);
    next.userSaid(null, a, signedOut: false);
    await pumpEventQueue();
    expect(next.unread.value, isTrue, reason: 'the same customer');
    next.userSaid(a, b, signedOut: false);
    await expectForgotten(next, clientId);

    // setUser after the list was read, and before init.
    await earlier();
    next = TelyBotReplies.fresh()..start(chatUrl(clientId), clientId);
    await pumpEventQueue();
    next.userSaid(null, b, signedOut: false);
    await expectForgotten(next, clientId);

    await earlier();
    next = TelyBotReplies.fresh();
    next.userSaid(null, b, signedOut: false);
    next.start(chatUrl(clientId), clientId);
    await expectForgotten(next, clientId);

    await earlier();
    next = TelyBotReplies.fresh();
    next.userSaid(null, null, signedOut: true);
    next.start(chatUrl(clientId), clientId);
    await expectForgotten(next, clientId);
  });

  test("a visitor's waits stay when the app says nothing, and into a sign-in", () async {
    const String clientId = 'tb_live_444444444444444444444444';
    await waitAndReply(TelyBotReplies.fresh(), clientId);
    expect((await stored(clientId)).containsKey('owner'), isFalse);

    final TelyBotReplies next = TelyBotReplies.fresh()..start(chatUrl(clientId), clientId);
    await pumpEventQueue();
    expect(next.unread.value, isTrue);
    next.userSaid(null, null, signedOut: false);
    await pumpEventQueue();
    expect(next.unread.value, isTrue, reason: 'setUser(null) with nobody before');
    next.userSaid(null, ownerMark(token('a')), signedOut: false);
    await pumpEventQueue();
    expect(next.unread.value, isTrue, reason: 'signing in carries on');
    expect((await stored(clientId))['owner'], ownerMark(token('a')));
  });

  test("setUser right behind init: the start's own look asks nothing for the one before", () async {
    const String clientId = 'tb_live_777777777777777777777777';
    final TelyBotReplies earlier = TelyBotReplies.fresh();
    earlier.userSaid(null, ownerMark(token('a')), signedOut: false);
    await waitAndReply(earlier, clientId);

    final int before = calls;
    int told = 0;
    final TelyBotReplies next = TelyBotReplies.fresh()..onReply = () => told++;
    next.start(chatUrl(clientId), clientId);
    next.userSaid(null, ownerMark(token('b')), signedOut: false);
    await pumpEventQueue();
    expect(calls, before);
    expect(told, 0);
    expect(next.unread.value, isFalse);
    expect(await raw(clientId), isNull);
  });
}
