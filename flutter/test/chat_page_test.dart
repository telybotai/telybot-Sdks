import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telybot/src/chat_page.dart';
import 'package:telybot/src/client_id.dart';
import 'package:telybot/src/visitor.dart';
import 'package:telybot/telybot.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

final Uri chat = Uri.parse('https://telybot.com/chat/tb_live_3f9a2c81');
const String token = 'aaa.bbb.ccc';

void main() {
  late _FakePlatform web;

  setUp(() {
    web = _FakePlatform();
    WebViewPlatform.instance = web;
    telyBotUserToken.value = null;
    telyBotVisitor.value = null;
  });

  test('a later load says who is signed in, in a URL that really loads', () {
    expect(laterLoadUrl(chat, token, 1).toString(), '$chat?again=1#user=aaa.bbb.ccc');
    expect(laterLoadUrl(chat, token, 2).toString(), '$chat?again=2#user=aaa.bbb.ccc');
    expect(laterLoadUrl(chat, null, 3), chat);
    expect(staysInChat(laterLoadUrl(chat, token, 1), chat), isTrue);
  });

  test('a first-load redirect reaches only the chat page on the host or its www. twin', () {
    const String path = '/chat/tb_live_3f9a2c81';
    bool follows(String to, {Uri? configured}) =>
        followsFirstLoadRedirect(Uri.parse(to), configured: configured ?? chat);
    expect(follows('https://telybot.com$path'), isTrue);
    expect(follows('https://WWW.telybot.com$path'), isTrue);
    expect(follows('https://www.telybot.com$path/'), isTrue);
    expect(follows('https://www.www.telybot.com$path'), isFalse);
    expect(follows('https://evil.example$path'), isFalse);
    expect(follows('https://telybot.com.evil.example$path'), isFalse);
    expect(follows('https://www.telybot.com/'), isFalse, reason: 'not the chat page');
    expect(follows('http://telybot.com$path'), isFalse, reason: 'never down to http');
    expect(follows('intent://telybot.com$path'), isFalse);
    expect(follows('https://example.in$path', configured: Uri.parse('https://www.example.in$path')), isTrue);
    final Uri local = Uri.parse('http://localhost:3000$path');
    expect(follows('https://localhost:3000$path', configured: local), isTrue);
    expect(follows('https://localhost$path', configured: local), isFalse, reason: 'another port');
    expect(follows('https://telybot.com:8443$path'), isFalse, reason: 'another port');
    expect(follows('https://telybot.com:443$path'), isTrue);
    expect(
      follows('https://localhost$path', configured: Uri.parse('http://localhost$path')),
      isTrue,
      reason: "one scheme's standard port to the other's",
    );
    expect(
      followsFirstLoadRedirect(local, configured: local, followed: Uri.parse('https://localhost:3000$path')),
      isFalse,
    );
  });

  test('which HTTP errors are the chat page failing', () {
    bool fails(String? url, {bool rendered = false}) => httpErrorIsTheChats(
          url == null ? null : Uri.parse(url),
          chatUrl: chat,
          loadRendered: rendered,
        );
    expect(fails('$chat?again=1'), isTrue);
    expect(fails('https://telybot.com/favicon.ico'), isFalse);
    expect(fails(null), isTrue);
    expect(fails(null, rendered: true), isFalse);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TelyBotChatPage(chatUrl: chat, embedded: true))));
    await tester.pump();
  }

  Future<void> retry(WidgetTester tester) async {
    await tester.tap(find.text('Try again'));
    await tester.pump();
  }

  testWidgets('an HTTP error shows Try again, and the retries carry the user', (WidgetTester tester) async {
    telyBotUserToken.value = token;
    await open(tester);
    expect(web.loads.single.fragment, 'user=aaa.bbb.ccc');
    expect(web.loads.single.hasQuery, isFalse);

    // Android's order: the error, then the start and finish of the error page.
    web.delegate.httpError!(const HttpResponseError(response: WebResourceResponse(uri: null, statusCode: 502)));
    web.delegate.started!('$chat');
    web.delegate.finished!('$chat');
    await tester.pump();
    expect(find.text('Try again'), findsOneWidget);
    expect(web.scripts, isEmpty, reason: 'nothing was delivered');

    await retry(tester);
    expect(web.loads.last.toString(), '$chat?again=1#user=aaa.bbb.ccc');
    web.delegate.resourceError!(const WebResourceError(errorCode: -2, description: 'offline', isForMainFrame: true));
    await tester.pump();
    await retry(tester);
    expect(web.loads.last.toString(), '$chat?again=2#user=aaa.bbb.ccc');
  });

  testWidgets('every finished load is told the user, empty when there is none', (WidgetTester tester) async {
    await open(tester);
    web.delegate.started!('$chat');
    web.delegate.finished!('$chat');
    await tester.pump();
    expect(web.scripts.single, contains('identify("")'));
    web.delegate.resourceError!(const WebResourceError(errorCode: -999, description: 'cancelled', isForMainFrame: true));
    await tester.pump();
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('a redirect elsewhere during the first load is refused', (WidgetTester tester) async {
    await open(tester);
    Future<NavigationDecision> go(String url) async =>
        await web.delegate.navigation!(NavigationRequest(url: url, isMainFrame: true));
    expect(await go('https://www.telybot.com/chat/tb_live_3f9a2c81'), NavigationDecision.navigate);
    expect(await go('https://portal.example/login'), NavigationDecision.prevent);
    await tester.pump();
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('dismiss() under a screen of the host leaves show() usable', (WidgetTester tester) async {
    TelyBot.init('tb_live_3f9a2c81');
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (BuildContext c) {
      context = c;
      return const SizedBox();
    })));
    bool done = false;
    unawaited(TelyBot.show(context).then((_) => done = true));
    await tester.pump(const Duration(seconds: 1));
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const Text('host'))));
    await tester.pump(const Duration(seconds: 1));
    TelyBot.dismiss();
    expect(TelyBot.isShowing, isFalse);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(done, isTrue);
    unawaited(TelyBot.show(context));
    expect(TelyBot.isShowing, isTrue);
    await tester.pump(const Duration(seconds: 1));
    TelyBot.dismiss();
    await tester.pump(const Duration(seconds: 1));
    expect(TelyBot.isShowing, isFalse);
  });

  // Both seen on a simulator, 2026-12-28.
  testWidgets('dismiss() then show() at once opens a new chat', (WidgetTester tester) async {
    TelyBot.init('tb_live_3f9a2c81');
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (BuildContext c) {
      context = c;
      return const SizedBox();
    })));
    unawaited(TelyBot.show(context));
    // A route's first frame is drawn off stage: two frames to see it.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TelyBotChatPage), findsOneWidget);
    TelyBot.dismiss();
    expect(TelyBot.isShowing, isFalse);
    unawaited(TelyBot.show(context));
    expect(TelyBot.isShowing, isTrue);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TelyBotChatPage), findsOneWidget);
    expect(TelyBot.isShowing, isTrue);
    TelyBot.dismiss();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TelyBotChatPage), findsNothing);
  });

  testWidgets('a second show() before the first frame still leaves its question', (WidgetTester tester) async {
    TelyBot.init('tb_live_3f9a2c81');
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (BuildContext c) {
      context = c;
      return const SizedBox();
    })));
    unawaited(TelyBot.show(context));
    unawaited(TelyBot.show(context, question: 'Is this in stock?'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TelyBotChatPage), findsOneWidget, reason: 'one chat, not two');
    web.delegate.started!(web.loads.last.toString());
    web.delegate.finished!(web.loads.last.toString());
    await tester.pump();
    expect(web.scripts.where((String s) => s.contains('prefill("Is this in stock?")')), hasLength(1));
    TelyBot.dismiss();
    await tester.pump(const Duration(seconds: 1));
  });
}

class _FakePlatform extends WebViewPlatform {
  final List<Uri> loads = <Uri>[];
  final List<String> scripts = <String>[];
  late _FakeDelegate delegate;

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) =>
      _FakeController(params, this);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) =>
      delegate = _FakeDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) =>
      _FakeWidget(params);
}

class _FakeController extends PlatformWebViewController {
  _FakeController(super.params, this.web) : super.implementation();

  final _FakePlatform web;

  @override
  Future<void> loadRequest(LoadRequestParams params) async => web.loads.add(params.uri);
  @override
  Future<void> runJavaScript(String javaScript) async => web.scripts.add(javaScript);
  @override
  Future<String?> getUserAgent() async => 'Test';
  @override
  Future<void> setUserAgent(String? userAgent) async {}
  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams javaScriptChannelParams) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}
}

class _FakeDelegate extends PlatformNavigationDelegate {
  _FakeDelegate(super.params) : super.implementation();

  NavigationRequestCallback? navigation;
  PageEventCallback? started;
  PageEventCallback? finished;
  WebResourceErrorCallback? resourceError;
  HttpResponseErrorCallback? httpError;

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback onNavigationRequest) async =>
      navigation = onNavigationRequest;
  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async => started = onPageStarted;
  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async => finished = onPageFinished;
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback onWebResourceError) async =>
      resourceError = onWebResourceError;
  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback onHttpError) async => httpError = onHttpError;
}

class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
