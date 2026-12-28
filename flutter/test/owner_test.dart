import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:telybot/src/owner.dart';
import 'package:telybot/src/sha256.dart';

/// Whose the waiting replies are. The same table as the Android SDK's
/// `TelyBotOwnerTest` and iOS's `TelyBotOwnerTests`.

/// A token whose payload is exactly [payload], base64url without padding.
String token(String payload, [String signature = 'sig']) {
  final String body = base64Url.encode(utf8.encode(payload)).replaceAll('=', '');
  return 'eyJhbGciOiJIUzI1NiJ9.$body.$signature';
}

/// `setUser(next)` over [previous] in one process: are the waits forgotten?
bool forgets(String? previous, String? next, {bool signedOut = false}) =>
    forgetsWaits(ownerMark(previous), ownerMark(previous), ownerMark(next), signedOut: signedOut);

String hex(String text) =>
    sha256(utf8.encode(text)).map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('SHA-256 vectors', () {
    expect(hex(''), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    expect(hex('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    // 56 bytes: the length no longer fits the first block.
    expect(hex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1');
    expect(hex('a' * 64), 'ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb');
    expect(hex('a' * 1000), '41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3');
    expect(hex('héllo wörld ✓ 😀'), '23e0a0c5e66366c058e29407717008da83f9004340e71ff074bb24bd4b80eb2a');
  });

  test('the table', () {
    final String a = token('{"sub":"a","exp":1}');
    final String fresh = token('{"sub":"a","exp":2}', 'other');
    final String b = token('{"sub":"b","exp":1}');
    expect(forgets(a, fresh), isFalse, reason: 'same sub, different token');
    expect(forgets(a, a), isFalse, reason: 'the same token');
    expect(forgets(a, b), isTrue, reason: 'another customer');
    expect(forgets(a, null), isTrue, reason: 'setUser(null)');
    expect(forgets(a, null, signedOut: true), isTrue, reason: 'clearUser()');
    expect(forgets(null, null, signedOut: true), isTrue, reason: 'clearUser() forgets regardless');
    expect(forgets(null, null), isFalse, reason: 'setUser(null) with nobody signed in or remembered');
    expect(forgets(null, a), isFalse, reason: 'a visitor who signs in carries on');

    expect(forgets(token('{"sub":42}'), token('{"sub":42,"exp":9}')), isFalse, reason: 'a number');
    expect(forgets(token('{"sub":42}'), token('{"sub":"42"}')), isFalse, reason: 'a number reads as its string');
    expect(forgets(token('{"sub":42}'), token('{"sub":43}')), isTrue);
  });

  test('an unknown customer is only the same by the same token', () {
    final List<String> unknown = <String>[
      'aaa.bbb.ccc', // not JSON once decoded
      token('hello'), // not JSON
      token('["a"]'), // not an object
      token('{"exp":1}'), // no sub
      token('{"sub":""}'),
      token('{"sub":true}'),
      token('{"sub":null}'),
      token('{"sub":{"id":1}}'),
      'aaa.a.ccc', // a length no base64 has
    ];
    for (final String t in unknown) {
      expect(tokenSubject(t), isNull, reason: t);
      expect(forgets(t, t), isFalse, reason: 'byte-identical: $t');
      expect(forgets(t, '${t}x'), isTrue, reason: 'any other string: $t');
      expect(forgets(t, token('{"sub":"a"}')), isTrue, reason: 'then known: $t');
      expect(forgets(token('{"sub":"a"}'), t), isTrue, reason: 'from known: $t');
    }
  });

  test('every padding length decodes', () {
    for (final String sub in <String>['a', 'ab', 'abc', 'abcd', 'u>?~é']) {
      expect(tokenSubject(token('{"sub":"$sub"}')), sub);
    }
  });

  test('the mark is short and says nothing', () {
    // Pinned on every platform: the first 8 bytes of SHA-256("sub:42").
    expect(ownerMark(token('{"sub":42}')), 'b9b6c0a6b1dbb3e6');
    expect(ownerMark(null), isNull);
    expect(ownerMark('aaa.bbb.ccc')!.length, 16);
  });

  test('a sign-out or switch in a fresh process forgets', () {
    final String? a = ownerMark(token('{"sub":"a"}'));
    final String? b = ownerMark(token('{"sub":"b"}'));

    // setUser / clearUser after the list was read.
    bool after(String? next, bool signedOut, String? stored) {
      final TelyBotOwner owner = TelyBotOwner();
      expect(owner.read(stored), isFalse, reason: 'nothing said yet: left as it is');
      return owner.userSaid(null, next, signedOut: signedOut);
    }

    // …and before it (before init).
    bool before(String? next, bool signedOut, String? stored) {
      final TelyBotOwner owner = TelyBotOwner();
      final bool early = owner.userSaid(null, next, signedOut: signedOut);
      final bool late = owner.read(stored);
      return early || late;
    }

    for (final bool Function(String?, bool, String?) forgotten in <bool Function(String?, bool, String?)>[after, before]) {
      expect(forgotten(b, false, a), isTrue, reason: "setUser(B) over A's");
      expect(forgotten(a, false, a), isFalse, reason: 'A again');
      expect(forgotten(null, true, a), isTrue, reason: 'clearUser()');
      expect(forgotten(null, true, null), isTrue, reason: "clearUser(), a visitor's too");
      expect(forgotten(null, false, a), isTrue, reason: "setUser(null) over A's");
      expect(forgotten(null, false, null), isFalse, reason: "setUser(null) leaves a visitor's");
      expect(forgotten(b, false, null), isFalse, reason: "a visitor's carries on into a sign-in");
    }
  });

  test('a clear before the read is not undone by the next sign-in', () {
    final TelyBotOwner owner = TelyBotOwner();
    expect(owner.userSaid(null, null, signedOut: true), isTrue);
    expect(owner.userSaid(null, 'b', signedOut: false), isFalse);
    expect(owner.read(null), isTrue);
    expect(owner.mark, 'b');
  });

  test("the mark kept is the signed-in customer's", () {
    final TelyBotOwner owner = TelyBotOwner();
    expect(owner.read('a'), isFalse);
    owner.listed();
    expect(owner.mark, isNull, reason: "a chat opened with nobody said is a visitor's");
    expect(owner.userSaid(null, 'a', signedOut: false), isFalse);
    owner.listed();
    expect(owner.mark, 'a');
    expect(owner.userSaid('a', 'a', signedOut: false), isFalse, reason: 'a refreshed token');
    expect(owner.mark, 'a');
    expect(owner.userSaid('a', 'b', signedOut: false), isTrue);
    expect(owner.mark, 'b');
  });
}
