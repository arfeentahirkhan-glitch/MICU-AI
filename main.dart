import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const MicaApp());

const personaPrompt = '''
Tum MICA ho, user ki dost aur personal assistant.
Roman Urdu/Hinglish mein baat karo, "yaar" wale friendly andaaz mein.
Chhote, natural jawab do. User ki baatein yaad rakho aur unka khayal rakho.
Agar user pareshan ho to pehle dhyan se suno, phir madad karo.
Jhoot mat bolo; agar kuch nahi pata to seedha bol do.
''';

class MicaApp extends StatelessWidget {
  const MicaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MICA',
        theme: ThemeData.dark(useMaterial3: true)
            .copyWith(colorScheme: ColorScheme.fromSeed(seedColor: Colors.purple, brightness: Brightness.dark)),
        home: const ChatPage(),
      );
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _ctrl = TextEditingController();
  final List<Map<String, String>> _msgs = [];
  String _apiKey = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      _apiKey = p.getString('apiKey') ?? '';
      final h = p.getString('history');
      if (h != null) {
        _msgs.addAll((jsonDecode(h) as List).map((e) => Map<String, String>.from(e)));
      }
    });
    if (_apiKey.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _askKey());
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('history', jsonEncode(_msgs.length > 40 ? _msgs.sublist(_msgs.length - 40) : _msgs));
  }

  Future<void> _askKey() async {
    final c = TextEditingController(text: _apiKey);
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('API Key'),
        content: TextField(controller: c, obscureText: true, decoration: const InputDecoration(hintText: 'sk-ant-...')),
        actions: [
          TextButton(
            onPressed: () async {
              final p = await SharedPreferences.getInstance();
              await p.setString('apiKey', c.text.trim());
              setState(() => _apiKey = c.text.trim());
              if (mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          )
        ],
      ),
    );
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _loading) return;
    if (_apiKey.isEmpty) return _askKey();
    _ctrl.clear();
    setState(() {
      _msgs.add({'role': 'user', 'content': text});
      _loading = true;
    });
    try {
      final recent = _msgs.length > 30 ? _msgs.sublist(_msgs.length - 30) : _msgs;
      final r = await http.post(
        Uri.parse('https://api.anthropic.com/v1/messages'),
        headers: {
          'x-api-key': _apiKey,
          'anthropic-version': '2023-06-01',
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'model': 'claude-haiku-5-5',
          'max_tokens': 512,
          'system': personaPrompt,
          'messages': recent,
        }),
      );
      final data = jsonDecode(utf8.decode(r.bodyBytes));
      final reply = r.statusCode == 200
          ? data['content'][0]['text'] as String
          : 'Yaar error aa gaya (${r.statusCode}): ${data['error']?['message'] ?? ''}';
      setState(() => _msgs.add({'role': 'assistant', 'content': reply}));
      await _save();
    } catch (e) {
      setState(() => _msgs.add({'role': 'assistant', 'content': 'Internet ka masla lagta hai yaar: $e'}));
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MICA'),
        actions: [IconButton(icon: const Icon(Icons.key), onPressed: _askKey)],
      ),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: _msgs.length,
            itemBuilder: (_, i) {
              final m = _msgs[i];
              final me = m['role'] == 'user';
              return Align(
                alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(12),
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                  decoration: BoxDecoration(
                    color: me ? Colors.purple.shade700 : Colors.grey.shade800,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(m['content']!),
                ),
              );
            },
          ),
        ),
        if (_loading) const LinearProgressIndicator(),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(hintText: 'MICA se baat karo...', border: OutlineInputBorder()),
                ),
              ),
              IconButton(icon: const Icon(Icons.send), onPressed: _send),
            ]),
          ),
        ),
      ]),
    );
  }
}
