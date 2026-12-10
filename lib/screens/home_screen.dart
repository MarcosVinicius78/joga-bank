import 'package:flutter/material.dart';

import '../services/session_store.dart';
import 'history_screen.dart';
import 'host_screen.dart';
import 'join_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SavedSession? _saved;
  static const green = Color(0xFF167C5A);
  static const navy = Color(0xFF102A43);

  @override
  void initState() {
    super.initState();
    SessionStore.load().then((value) {
      if (mounted) setState(() => _saved = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8F7),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 166,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [green, Color(0xFF0D654A)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x22102A43),
                          blurRadius: 18,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/jogabank_emblema.png',
                            width: 78,
                            height: 78,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 18),
                        const Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'JOGABANK',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.1,
                                ),
                              ),
                              SizedBox(height: 5),
                              Text(
                                'Banco de jogos',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'Banco digital para jogos de tabuleiro',
                    style: TextStyle(
                      color: navy,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Seu jogo. Seu banco. Suas regras.',
                    style: TextStyle(
                      color: green,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 26),
                  FilledButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Criar partida'),
                    style: FilledButton.styleFrom(
                      backgroundColor: navy,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const HostScreen())),
                  ),
                  if (_saved != null) ...[
                    const SizedBox(height: 12),
                    _secondaryAction(
                      context,
                      icon: Icons.history_rounded,
                      label: 'Retomar última partida',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _saved!.isHost
                              ? const HostScreen(resume: true)
                              : JoinScreen(resumeSession: _saved!),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  _secondaryAction(
                    context,
                    icon: Icons.qr_code_scanner_rounded,
                    label: 'Entrar em uma partida',
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const JoinScreen())),
                  ),
                  const SizedBox(height: 6),
                  TextButton.icon(
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: const Text('Histórico de partidas'),
                    style: TextButton.styleFrom(
                      foregroundColor: green,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const HistoryScreen())),
                  ),
                  const SizedBox(height: 22),
                  Center(
                    child: Text(
                      'Projeto independente • V1.0',
                      style: TextStyle(
                        color: navy.withValues(alpha: .58),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _secondaryAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: green,
        side: BorderSide(color: navy.withValues(alpha: .28)),
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      onPressed: onPressed,
    );
  }
}
