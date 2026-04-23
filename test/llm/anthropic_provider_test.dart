import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shipnotes/src/llm/anthropic_provider.dart';
import 'package:test/test.dart';

class _MockClient extends Mock implements http.Client {}

class _FakeUri extends Fake implements Uri {}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeUri());
  });

  group('AnthropicProvider', () {
    late _MockClient client;
    late AnthropicProvider provider;

    setUp(() {
      client = _MockClient();
      provider = AnthropicProvider(client: client, apiKey: 'test-key');
    });

    void stubPost(http.Response response) {
      when(
        () => client.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => response);
    }

    test('successful call returns content[0].text', () async {
      stubPost(
        http.Response(
          jsonEncode({
            'content': [
              {'type': 'text', 'text': 'The response text.'},
            ],
          }),
          200,
        ),
      );
      final text = await provider.complete(prompt: 'Hello', maxTokens: 100);
      expect(text, 'The response text.');
    });

    test('non-200 response throws with status code and body', () async {
      stubPost(http.Response('{"error": "bad input"}', 400));
      await expectLater(
        provider.complete(prompt: 'Hello', maxTokens: 100),
        throwsA(
          isA<LLMProviderException>()
              .having((e) => e.message, 'message', contains('400'))
              .having((e) => e.message, 'message', contains('bad input')),
        ),
      );
    });

    test('unexpected JSON shape throws with raw body included', () async {
      stubPost(http.Response('{"something": "else"}', 200));
      await expectLater(
        provider.complete(prompt: 'Hello', maxTokens: 100),
        throwsA(
          isA<LLMProviderException>().having(
            (e) => e.message,
            'message',
            contains('{"something": "else"}'),
          ),
        ),
      );
    });

    test('missing API key throws at construction, before any HTTP call', () {
      final freshClient = _MockClient();
      expect(
        () => AnthropicProvider(
          client: freshClient,
          environment: const <String, String>{},
        ),
        throwsA(isA<LLMProviderException>()),
      );
      verifyNever(
        () => freshClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      );
    });

    test('sends correct endpoint, headers, and body', () async {
      stubPost(
        http.Response(
          jsonEncode({
            'content': [
              {'type': 'text', 'text': 'ok'},
            ],
          }),
          200,
        ),
      );
      await provider.complete(
        prompt: 'Hi there',
        maxTokens: 50,
        model: 'claude-foo',
      );
      final captured = verify(
        () => client.post(
          captureAny(),
          headers: captureAny(named: 'headers'),
          body: captureAny(named: 'body'),
        ),
      ).captured;
      final uri = captured[0] as Uri;
      final headers = captured[1] as Map<String, String>;
      final body = captured[2] as String;
      expect(uri.toString(), AnthropicProvider.endpoint);
      expect(headers['x-api-key'], 'test-key');
      expect(headers['anthropic-version'], AnthropicProvider.apiVersion);
      expect(headers['content-type'], 'application/json');
      final bodyJson = jsonDecode(body) as Map<String, dynamic>;
      expect(bodyJson['model'], 'claude-foo');
      expect(bodyJson['max_tokens'], 50);
      final messages = bodyJson['messages'] as List;
      expect(messages.first, {'role': 'user', 'content': 'Hi there'});
    });

    test('uses default model when none is passed', () async {
      stubPost(
        http.Response(
          jsonEncode({
            'content': [
              {'type': 'text', 'text': 'ok'},
            ],
          }),
          200,
        ),
      );
      await provider.complete(prompt: 'Hi', maxTokens: 10);
      final captured = verify(
        () => client.post(
          any(),
          headers: any(named: 'headers'),
          body: captureAny(named: 'body'),
        ),
      ).captured;
      final bodyJson = jsonDecode(captured.single as String) as Map;
      expect(bodyJson['model'], AnthropicProvider.defaultModel);
    });
  });
}
