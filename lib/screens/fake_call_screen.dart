import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class FakeCallScreen extends StatefulWidget {
  const FakeCallScreen({super.key});

  @override
  State<FakeCallScreen> createState() => _FakeCallScreenState();
}

class _FakeCallScreenState extends State<FakeCallScreen> {
  bool _isRinging = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: _isRinging ? _buildIncomingCall() : _buildActiveCall(),
    );
  }

  Widget _buildIncomingCall() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Spacer(),
        CircleAvatar(
          radius: 50,
          backgroundColor: Colors.white10,
          child: Icon(Icons.person, size: 60, color: Colors.white.withOpacity(0.5)),
        ),
        const SizedBox(height: 20),
        Text('Mãe', style: GoogleFonts.inter(fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold)),
        Text('Chamada de voz...', style: GoogleFonts.inter(color: Colors.white70)),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 60),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _callAction(Icons.close, 'Recusar', Colors.red, () => Navigator.pop(context)),
              _callAction(Icons.check, 'Aceitar', Colors.green, () => setState(() => _isRinging = false)),
            ],
          ),
        )
      ],
    );
  }

  Widget _buildActiveCall() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(height: 80),
        Text('Mãe', style: GoogleFonts.inter(fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold)),
        const Text('00:04', style: TextStyle(color: Colors.white70)),
        const Spacer(),
        Wrap(
          spacing: 40,
          runSpacing: 40,
          alignment: WrapAlignment.center,
          children: [
            _smallAction(Icons.mic_off, 'Mudo'),
            _smallAction(Icons.grid_view, 'Teclado'),
            _smallAction(Icons.volume_up, 'Alto-falante'),
            _smallAction(Icons.add, 'Adicionar'),
            _smallAction(Icons.videocam, 'Vídeo'),
            _smallAction(Icons.person, 'Contatos'),
          ],
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.only(bottom: 60),
          child: FloatingActionButton(
            backgroundColor: Colors.red,
            onPressed: () => Navigator.pop(context),
            child: const Icon(Icons.call_end, color: Colors.white),
          ),
        )
      ],
    );
  }

  Widget _callAction(IconData icon, String label, Color color, VoidCallback onTap) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 70, height: 70,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 35),
          ),
        ),
        const SizedBox(height: 10),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
      ],
    );
  }

  Widget _smallAction(IconData icon, String label) {
    return Column(
      children: [
        Container(
          width: 60, height: 60,
          decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), shape: BoxShape.circle),
          child: Icon(icon, color: Colors.white),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}
