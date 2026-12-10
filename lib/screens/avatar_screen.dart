import 'package:flutter/material.dart';

class AvatarScreen extends StatefulWidget {
  const AvatarScreen({
    super.key,
    required this.currentAvatar,
    required this.onSave,
  });

  final String currentAvatar;
  final Future<void> Function(String avatar) onSave;

  @override
  State<AvatarScreen> createState() => _AvatarScreenState();
}

class _AvatarScreenState extends State<AvatarScreen> {
  static const avatars = [
    '😀',
    '😎',
    '🤓',
    '🦊',
    '🐼',
    '🐯',
    '🦁',
    '🐸',
    '🚀',
    '💎',
    '🎯',
    '🏆',
  ];
  late String _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selected = avatars.contains(widget.currentAvatar)
        ? widget.currentAvatar
        : avatars.first;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await widget.onSave(_selected);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF5F8F7),
        appBar: AppBar(title: const Text('Personalizar avatar')),
        body: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Card(
              color: const Color(0xFF167C5A),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(_selected, style: const TextStyle(fontSize: 64)),
                    const SizedBox(height: 8),
                    const Text('Escolha como você aparece na partida',
                        style: TextStyle(color: Colors.white, fontSize: 16)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 4,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  children: avatars
                      .map((avatar) => InkWell(
                            onTap: () => setState(() => _selected = avatar),
                            borderRadius: BorderRadius.circular(18),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              decoration: BoxDecoration(
                                color: _selected == avatar
                                    ? const Color(0xFFE5F7EF)
                                    : const Color(0xFFF3F6F7),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                    color: _selected == avatar
                                        ? const Color(0xFF167C5A)
                                        : Colors.transparent,
                                    width: 2),
                              ),
                              child: Center(
                                  child: Text(avatar,
                                      style: const TextStyle(fontSize: 32))),
                            ),
                          ))
                      .toList(),
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(_saving ? 'Salvando...' : 'Salvar avatar'),
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: const Color(0xFF102A43)),
            ),
          ],
        ),
      );
}
