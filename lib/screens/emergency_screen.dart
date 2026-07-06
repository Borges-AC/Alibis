import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'trusted_contacts_screen.dart';
import 'fake_call_screen.dart';
import 'camera_screen.dart';
import '../services/location_service.dart';
import '../services/audio_service.dart';
import 'package:latlong2/latlong.dart' as ll;

class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  bool _isSosActive = false;
  bool _isRecording = false;
  final LocationService _locationService = LocationService();
  final AudioService _audioService = AudioService();
  StreamSubscription<DocumentSnapshot>? _sosSubscription;
  ll.LatLng _currentPosition = const ll.LatLng(-23.5505, -46.6333);

  @override
  void initState() {
    super.initState();
    _checkSosStatus();
    _checkRecordingStatus();
    _getCurrentLocation();
  }

  Future<void> _checkRecordingStatus() async {
    final recording = await _audioService.isRecording();
    if (mounted) {
      setState(() {
        _isRecording = recording;
      });
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      Position position = await Geolocator.getCurrentPosition();
      if (mounted) {
        setState(() {
          _currentPosition = ll.LatLng(position.latitude, position.longitude);
        });
      }
    } catch (e) {
      debugPrint('Erro ao obter localização: $e');
    }
  }

  void _checkSosStatus() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _sosSubscription = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots()
          .listen((snapshot) {
        if (snapshot.exists && mounted) {
          final data = snapshot.data() as Map<String, dynamic>;
          setState(() {
            _isSosActive = data['is_sos_active'] ?? false;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _sosSubscription?.cancel();
    super.dispose();
  }

  Future<void> _toggleAudioRecording() async {
    if (_isRecording) {
      await _audioService.stopRecording();
      setState(() => _isRecording = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gravação salva e disponível na Galeria.')),
        );
      }
    } else {
      final started = await _audioService.startRecording();
      if (started) {
        setState(() => _isRecording = true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Gravação em segundo plano iniciada.')),
          );
        }
      }
    }
  }

  Future<void> _toggleSOS() async {
    final newState = !_isSosActive;
    
    try {
      if (newState) {
        await _locationService.startTracking();
        await _locationService.setSosStatus(true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('SOS ATIVADO! Localização compartilhada.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } else {
        _locationService.stopTracking();
        await _locationService.setSosStatus(false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('SOS Desativado.'),
              backgroundColor: Colors.blue,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    }
  }

  Future<void> _makeCall(String number) async {
    final Uri url = Uri.parse('tel:$number');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final double scale = MediaQuery.of(context).size.width / 402;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text('EMERGÊNCIA', style: GoogleFonts.shareTech(letterSpacing: 2)),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(24 * scale),
        child: Column(
          children: [
            SizedBox(height: 40 * scale),
            
            // Botão de Pânico com Layout Estático
            SizedBox(
              width: 200 * scale,
              height: 200 * scale,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (_isSosActive)
                    Positioned.fill(
                      child: Center(
                        child: _PulseCircle(scale: scale),
                      ),
                    ),
                  GestureDetector(
                    onLongPress: _toggleSOS,
                    child: Container(
                      width: 200 * scale,
                      height: 200 * scale,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isSosActive ? Colors.red.shade900 : Colors.red,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red.withOpacity(0.3),
                            blurRadius: 30,
                            spreadRadius: 5,
                          )
                        ],
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isSosActive ? Icons.security : Icons.warning_amber_rounded, 
                              size: 60 * scale, 
                              color: Colors.white
                            ),
                            Text(
                              _isSosActive ? 'ATIVO' : 'SOS',
                              style: GoogleFonts.shareTech(
                                color: Colors.white,
                                fontSize: 32 * scale,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20 * scale),
            Text(
              _isSosActive ? 'Segure para desativar SOS' : 'Segure para ativar SOS',
              style: GoogleFonts.inter(color: colorScheme.onSurface.withOpacity(0.5)),
            ),
            
            // Status SOS (Mantendo espaço reservado para evitar layout jump)
            Opacity(
              opacity: _isSosActive ? 1.0 : 0.0,
              child: Column(
                children: [
                  SizedBox(height: 32 * scale),
                  Text(
                    'MODO SOS ATIVADO',
                    style: GoogleFonts.shareTech(color: Colors.red, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),

            SizedBox(height: 40 * scale),
            
            // Contatos Padrão
            _buildActionTile('POLÍCIA MILITAR', '190', Icons.local_police, Colors.redAccent, scale, () => _makeCall('190')),
            _buildActionTile('SAMU', '192', Icons.medical_services, Colors.orange, scale, () => _makeCall('192')),
            _buildActionTile('CONTATOS DE CONFIANÇA', 'Configurar', Icons.family_restroom, colorScheme.primary, scale, () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const TrustedContactsScreen()));
            }),

            SizedBox(height: 32 * scale),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'FERRAMENTAS DE PROTEÇÃO',
                style: GoogleFonts.shareTech(
                  color: colorScheme.onSurface.withOpacity(0.5),
                  fontSize: 14 * scale,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            SizedBox(height: 16 * scale),

            _buildActionTile('LIGAÇÃO FAKE', 'Simular chamada recebida', Icons.phone_callback_outlined, Colors.blue, scale, () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const FakeCallScreen()));
            }),
            
            _buildActionTile(
              'GRAVAÇÃO SILENCIOSA', 
              _isRecording ? 'Gravando em segundo plano...' : 'Gravar áudio ocultamente', 
              _isRecording ? Icons.mic : Icons.mic_off_outlined, 
              _isRecording ? Colors.red : Colors.purple, 
              scale, 
              _toggleAudioRecording
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionTile(String title, String sub, IconData icon, Color color, double scale, VoidCallback onTap) {
    return Card(
      margin: EdgeInsets.only(bottom: 16 * scale),
      elevation: 0,
      color: color.withOpacity(0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20 * scale),
        side: BorderSide(color: color.withOpacity(0.1)),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: EdgeInsets.symmetric(horizontal: 20 * scale, vertical: 8 * scale),
        leading: Icon(icon, color: color, size: 28 * scale),
        title: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 14 * scale)),
        subtitle: Text(sub, style: GoogleFonts.shareTech(color: color.withOpacity(0.7))),
        trailing: Icon(Icons.arrow_forward_ios, size: 14 * scale, color: color.withOpacity(0.3)),
      ),
    );
  }
}

class _PulseCircle extends StatefulWidget {
  final double scale;
  const _PulseCircle({required this.scale});

  @override
  State<_PulseCircle> createState() => _PulseCircleState();
}

class _PulseCircleState extends State<_PulseCircle> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          width: (200 * widget.scale) + (100 * widget.scale * _controller.value),
          height: (200 * widget.scale) + (100 * widget.scale * _controller.value),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.red.withOpacity(1 - _controller.value),
          ),
        );
      },
    );
  }
}
