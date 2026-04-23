import 'package:shipnotes/src/llm/prompt_template.dart';
import 'package:test/test.dart';

void main() {
  group('PromptTemplate.render', () {
    test('successful render with all variables supplied', () {
      final t = PromptTemplate('Hello {{name}}! Welcome to {{place}}.');
      expect(
        t.render({'name': 'Alice', 'place': 'Wonderland'}),
        'Hello Alice! Welcome to Wonderland.',
      );
    });

    test('unresolved template variable throws with its name', () {
      final t = PromptTemplate('Hello {{name}}, code is {{secret}}.');
      expect(
        () => t.render({'name': 'Alice'}),
        throwsA(
          isA<PromptTemplateException>().having(
            (e) => e.message,
            'message',
            contains('secret'),
          ),
        ),
      );
    });

    test('extra values in the map are silently ignored', () {
      final t = PromptTemplate('Hello {{name}}.');
      expect(
        t.render({'name': 'Alice', 'unused': 'value', 'other': 'thing'}),
        'Hello Alice.',
      );
    });

    test('repeated placeholder is substituted everywhere', () {
      final t = PromptTemplate(
        'Version {{v}} released on {{date}}. See v{{v}}.',
      );
      expect(
        t.render({'v': '1.2.3', 'date': '2026-04-23'}),
        'Version 1.2.3 released on 2026-04-23. See v1.2.3.',
      );
    });

    test('empty template renders to empty string', () {
      final t = PromptTemplate('');
      expect(t.render(const {}), '');
    });

    test('template with no placeholders renders unchanged', () {
      final t = PromptTemplate('Just plain text, nothing special.');
      expect(t.render(const {}), 'Just plain text, nothing special.');
    });

    test(
      'unresolved message lists all missing variables sorted alphabetically',
      () {
        final t = PromptTemplate('{{z}} {{a}} {{m}} {{a}}');
        expect(
          () => t.render(const {}),
          throwsA(
            isA<PromptTemplateException>().having(
              (e) => e.message,
              'message',
              'Template has unresolved variable(s): a, m, z',
            ),
          ),
        );
      },
    );
  });

  group('PromptTemplate.loadFromAsset', () {
    test('loads release_notes.prompt from the package', () async {
      final t = await PromptTemplate.loadFromAsset(
        'lib/src/llm/prompts/release_notes.prompt',
      );
      expect(t.raw, contains('{{app_name}}'));
      expect(t.raw, contains('{{locales_human}}'));
      expect(t.raw, contains('{{commit_list}}'));
    });

    test('rejects paths that do not start with lib/', () async {
      await expectLater(
        PromptTemplate.loadFromAsset('src/llm/prompts/release_notes.prompt'),
        throwsA(isA<PromptTemplateException>()),
      );
    });
  });
}
