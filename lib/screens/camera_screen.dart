import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'dart:async';
import 'dart:io';
import '../main.dart';
import '../services/video_service.dart';

class CameraScreen extends StatefulWidget {
  final bool silentMode;
  const CameraScreen({super.key, this.silentMode = false});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

enum CameraView { local, scanning, transmitting, remote }

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  CameraView _currentView = CameraView.local;
  String? _remoteSessionId;
  String? _myIp;
  String? _pairingCode;
  bool _isRecording = false;
  Timer? _transmissionTimer;
  String? _remoteFrameUrl;
  final TextEditingController _codeController = TextEditingController();
  final VideoService _videoService = VideoService();

  @override
  void initState() {
    super.initState();
    _checkPermissionsAndInit();
  }

  Future<void> _checkPermissionsAndInit() async {
    await [Permission.camera, Permission.microphone].request();
    _initializeLocalCamera();
  }

  Future<void> _initializeLocalCamera() async {
    if (cameras.isEmpty) return;
    
    // Se já houver um controle ativo, encerra a transmissão anterior antes de re-iniciar
    await _endTransmission();

    // Alterado para Low: Garante que os frames sejam minúsculos e a transmissão instantânea
    _controller = CameraController(cameras[0], ResolutionPreset.low, enableAudio: true);
    try {
      await _controller!.initialize();
      if (mounted) {
        setState(() => _currentView = CameraView.local);
        if (widget.silentMode) _toggleRecording();
      }
    } catch (e) {
      debugPrint('Erro ao iniciar câmera: $e');
    }
  }

  Future<void> _prepareTransmission() async {
    // 1. Gerar o código primeiro
    final random = (100000 + (DateTime.now().millisecondsSinceEpoch % 900000)).toString();
    
    setState(() {
      _pairingCode = random;
      _currentView = CameraView.transmitting;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        // 2. Criar o documento no Firestore
        await FirebaseFirestore.instance.collection('camera_sessions').doc(_pairingCode).set({
          'ownerId': user.uid,
          'ownerName': user.displayName ?? 'Amigo',
          'active': true,
          'lastFrameUrl': null,
          'status': 'conectando',
          'createdAt': FieldValue.serverTimestamp(),
          'lastPing': FieldValue.serverTimestamp(),
        });
        
        debugPrint('Sessão criada no Firestore: $_pairingCode');
        
        // 3. Iniciar a transmissão
        _startFrameTransmission();
      }
    } catch (e) {
      debugPrint('Erro ao preparar transmissão: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Falha na conexão: $e')),
        );
        _initializeLocalCamera();
      }
    }
  }

  bool _isTransmitting = false;

  Future<void> _transmitFrame() async {
    if (_pairingCode == null || _isTransmitting) return;
    if (_controller == null || !_controller!.value.isInitialized) return;

    final docRef = FirebaseFirestore.instance.collection('camera_sessions').doc(_pairingCode);

    try {
      _isTransmitting = true;
      
      // 1. Pulso de vida (Timeout generoso para evitar logs de erro)
      await docRef.update({
        'lastPing': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 15)).catchError((_){});

      // 2. Captura o Frame
      if (!mounted || _controller == null || !_controller!.value.isInitialized) return;
      final XFile image = await _controller!.takePicture().timeout(const Duration(seconds: 15));
      
      // 3. Upload (20s)
      final File file = File(image.path);
      final bytes = await file.readAsBytes();
      final ref = FirebaseStorage.instance.ref().child('camera_frames/$_pairingCode.jpg');
      
      await ref.putData(bytes, SettableMetadata(
        contentType: 'image/jpeg', 
        cacheControl: 'no-cache, max-age=0',
      )).timeout(const Duration(seconds: 25));
      
      final String url = await ref.getDownloadURL();
      final finalUrl = '$url?t=${DateTime.now().millisecondsSinceEpoch}';

      await docRef.update({
        'lastFrameUrl': finalUrl,
        'lastUpdate': FieldValue.serverTimestamp(),
        'status': 'online',
      });
      
      if (await file.exists()) await file.delete();
      
    } catch (e) {
      // Log silencioso para não poluir se for apenas uma oscilação de rede
      if (e.toString().contains('TimeoutException')) {
        debugPrint('Transmissão: Rede lenta, pulando frame...');
      } else {
        debugPrint('Falha crítica na transmissão: $e');
      }
      
      await docRef.update({'status': 'instável'}).catchError((_){});
    } finally {
      _isTransmitting = false;
    }
  }

  void _startFrameTransmission() {
    _transmissionTimer?.cancel();
    
    // Primeira transmissão imediata
    _transmitFrame();

    // Aumentado para 10 segundos o intervalo entre frames para garantir 
    // estabilidade total em hardware de entrada como o SM-A145M.
    _transmissionTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (_currentView != CameraView.transmitting || !mounted) {
        timer.cancel();
        return;
      }
      _transmitFrame();
    });
  }

  bool _isConnecting = false;
  Future<void> _connectViaCode(String code) async {
    if (code.length < 6 || _isConnecting) return;

    setState(() {
      _isConnecting = true;
      _currentView = CameraView.remote;
      _remoteSessionId = code;
    });

    try {
      final doc = await FirebaseFirestore.instance.collection('camera_sessions').doc(code).get();
      if (doc.exists && doc.data()?['active'] == true) {
        // Sessão encontrada e ativa
        if (mounted) setState(() => _isConnecting = false);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Código inválido ou sessão expirada.')),
          );
          _isConnecting = false;
          _initializeLocalCamera();
        }
      }
    } catch (e) {
      if (mounted) {
        _isConnecting = false;
        _initializeLocalCamera();
      }
    }
  }

  Future<void> _endTransmission() async {
    _transmissionTimer?.cancel();
    _transmissionTimer = null;
    
    if (_pairingCode != null) {
      final codeToDelete = _pairingCode;
      _pairingCode = null; // Limpa localmente primeiro para evitar loops
      
      try {
        final docRef = FirebaseFirestore.instance.collection('camera_sessions').doc(codeToDelete);
        await docRef.update({
          'active': false, 
          'status': 'desconectado',
          'lastPing': FieldValue.serverTimestamp()
        });
        
        // Remove o último frame do storage para economizar espaço
        await FirebaseStorage.instance.ref().child('camera_frames/$codeToDelete.jpg').delete().catchError((_){});
        debugPrint('Sessão $codeToDelete encerrada e limpa.');
      } catch (e) {
        debugPrint('Erro ao limpar sessão: $e');
      }
    }
  }

  @override
  void dispose() {
    _endTransmission();
    _stopRecordingOnExit();
    _controller?.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _stopRecordingOnExit() async {
    if (_isRecording && _controller != null && _controller!.value.isRecordingVideo) {
      try {
        XFile videoFile = await _controller!.stopVideoRecording();
        await _videoService.saveVideoLocally(videoFile.path);
        debugPrint('Gravação automática salva ao sair.');
      } catch (e) {
        debugPrint('Erro ao salvar gravação automática no dispose: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(_getTitle(), style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 18)),
        backgroundColor: Colors.black.withValues(alpha: 0.4),
        elevation: 0,
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          if (_currentView == CameraView.local) ...[
            IconButton(
              icon: const Icon(Icons.qr_code_2_rounded),
              onPressed: _prepareTransmission,
              tooltip: 'Gerar QR para meu amigo',
            ),
            IconButton(
              icon: const Icon(Icons.qr_code_scanner_rounded),
              onPressed: () => setState(() => _currentView = CameraView.scanning),
              tooltip: 'Escanear celular do amigo',
            ),
          ] else
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: _initializeLocalCamera,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          _buildMainContent(),
          if (_currentView != CameraView.scanning && _currentView != CameraView.transmitting)
            _buildOverlays(colorScheme),
          _buildBottomControls(colorScheme),
        ],
      ),
    );
  }

  String _getTitle() {
    switch (_currentView) {
      case CameraView.local: return 'MINHA CÂMERA';
      case CameraView.scanning: return 'ESCANEAR QR';
      case CameraView.transmitting: return 'MEU CÓDIGO';
      case CameraView.remote: return 'MONITORANDO';
    }
  }

  Widget _buildMainContent() {
    switch (_currentView) {
      case CameraView.local:
        return (_controller?.value.isInitialized ?? false)
            ? SizedBox.expand(child: CameraPreview(_controller!))
            : const Center(child: CircularProgressIndicator(color: Colors.white));
      
      case CameraView.scanning:
        return Stack(
          children: [
            MobileScanner(
              onDetect: (capture) {
                final List<Barcode> barcodes = capture.barcodes;
                for (final barcode in barcodes) {
                  if (barcode.rawValue != null) {
                    _connectViaCode(barcode.rawValue!);
                  }
                }
              },
            ),
            Positioned(
              bottom: 100,
              left: 40,
              right: 40,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'OU DIGITE O CÓDIGO',
                      style: GoogleFonts.inter(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _codeController,
                      style: GoogleFonts.shareTech(color: Colors.white, fontSize: 24, letterSpacing: 4),
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: InputDecoration(
                        counterText: "",
                        hintText: "000000",
                        hintStyle: TextStyle(color: Colors.white24),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.blueAccent)),
                      ),
                      onChanged: (val) {
                        if (val.length == 6) {
                          _connectViaCode(val);
                          FocusScope.of(context).unfocus();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        );

      case CameraView.transmitting:
        return Stack(
          children: [
            // Mantém o preview da câmera ativo (quase invisível) para garantir que o hardware não pause
            if (_controller != null && _controller!.value.isInitialized)
              SizedBox.expand(child: Opacity(opacity: 0.01, child: CameraPreview(_controller!))),
            
            Container(
              color: Colors.black.withValues(alpha: 0.9),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  margin: const EdgeInsets.symmetric(horizontal: 40),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      QrImageView(
                        data: _pairingCode ?? '000000', 
                        size: 200,
                        eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: Colors.black),
                        dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: Colors.black),
                      ),
                      const SizedBox(height: 24),
                      Text('Código de Pareamento', 
                           style: GoogleFonts.inter(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.blueAccent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          _pairingCode ?? '------',
                          style: GoogleFonts.shareTech(color: Colors.blueAccent, fontSize: 32, letterSpacing: 8),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Peça para seu amigo escanear ou digitar este código.', 
                           textAlign: TextAlign.center,
                           style: GoogleFonts.inter(color: Colors.black54, fontSize: 13)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );

      case CameraView.remote:
        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('camera_sessions').doc(_remoteSessionId).snapshots(),
          builder: (context, snapshot) {
            String? frameUrl;
            Timestamp? lastUpdate;
            String status = 'conectando...';
            
            if (snapshot.hasData && snapshot.data!.exists) {
              final data = snapshot.data!.data() as Map<String, dynamic>;
              frameUrl = data['lastFrameUrl'];
              lastUpdate = data['lastUpdate'];
              status = data['status'] ?? 'conectando';
              if (frameUrl != null) _remoteFrameUrl = frameUrl;

              // Verifica se o transmissor parou de responder (lastPing)
              final lastPing = data['lastPing'] as Timestamp?;
              if (lastPing != null) {
                final diff = DateTime.now().difference(lastPing.toDate()).inSeconds;
                if (diff > 10) status = 'amigo offline';
              }
            }

            return Container(
              color: Colors.black,
              child: Center(
                child: _remoteFrameUrl != null
                    ? Stack(
                        alignment: Alignment.center,
                        children: [
                          Image.network(
                            _remoteFrameUrl!,
                            key: ValueKey(lastUpdate?.millisecondsSinceEpoch ?? _remoteFrameUrl),
                            gaplessPlayback: true,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => const Icon(Icons.broken_image, color: Colors.white24, size: 50),
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return const Center(child: CircularProgressIndicator(color: Colors.blueAccent));
                            },
                          ),
                          Positioned(
                            top: 20,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: (status == 'online' ? Colors.green : Colors.orange).withOpacity(0.8),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(status.toUpperCase(), 
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.sensors_rounded, size: 80, color: Colors.blueAccent),
                          const SizedBox(height: 16),
                          Text('SINCRONIZANDO SINAL', 
                               style: GoogleFonts.inter(color: Colors.white, letterSpacing: 2, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white10),
                            ),
                            child: Text(status.toUpperCase(), 
                                 style: GoogleFonts.inter(color: Colors.blueAccent, fontSize: 11, fontWeight: FontWeight.w600)),
                          ),
                          const SizedBox(height: 24),
                          Text('CÓDIGO: $_remoteSessionId', 
                               style: GoogleFonts.shareTech(color: Colors.white70, fontSize: 18)),
                          const SizedBox(height: 32),
                          const CircularProgressIndicator(color: Colors.blueAccent, strokeWidth: 2),
                        ],
                      ),
              ),
            );
          },
        );
    }
  }

  Widget _buildOverlays(ColorScheme colorScheme) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 60, 
      left: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: (_currentView == CameraView.remote ? Colors.blue : (_isRecording ? Colors.red : Colors.grey)).withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(
                  _currentView == CameraView.remote 
                    ? 'MONITORANDO' 
                    : (_currentView == CameraView.transmitting ? 'TRANSMITINDO' : (_isRecording ? 'GRAVANDO' : 'CÂMERA')),
                  style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1)
                ),
              ],
            ),
          ),
          if (_isRecording)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '00:12:45',
                style: GoogleFonts.shareTech(color: Colors.white, fontSize: 20, shadows: [const Shadow(blurRadius: 10)]),
              ),
            ),
        ],
      ),
    );
  }

  int _currentCameraIndex = 0;

  Future<void> _flipCamera() async {
    if (cameras.isEmpty) return;
    _currentCameraIndex = (_currentCameraIndex + 1) % cameras.length;
    await _controller?.dispose();
    _controller = CameraController(cameras[_currentCameraIndex], ResolutionPreset.high);
    try {
      await _controller!.initialize();
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Erro ao alternar câmera: $e');
    }
  }

  Future<void> _takeScreenshot() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      await _controller!.takePicture();
      // Em um app real, salvaríamos no Firestore ou na galeria
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Screenshot capturado com sucesso!')),
        );
      }
    } catch (e) {
      debugPrint('Erro ao capturar screenshot: $e');
    }
  }

  Widget _buildBottomControls(ColorScheme colorScheme) {
    if (_currentView == CameraView.scanning || _currentView == CameraView.transmitting) return const SizedBox();
    return Positioned(
      bottom: 0, left: 0, right: 0,
      child: Container(
        padding: const EdgeInsets.only(bottom: 40, top: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Colors.black.withValues(alpha: 0.8), Colors.transparent],
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildBtn(Icons.mic_none_rounded, 'ÁUDIO'),
            _buildBtn(Icons.videocam_rounded, 'VÍDEO'),
            _buildRecordBtn(),
            _buildBtn(Icons.screenshot_rounded, 'PRINT', onTap: _takeScreenshot),
            _buildBtn(Icons.flip_camera_ios_rounded, 'INVERTER', onTap: _flipCamera),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleRecording() async {
    if (_controller == null || !_controller!.value.isInitialized) return;

    if (_isRecording) {
      try {
        XFile videoFile = await _controller!.stopVideoRecording();
        setState(() => _isRecording = false);
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Salvando vídeo no celular...')),
          );
        }

        await _videoService.saveVideoLocally(videoFile.path);
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Vídeo salvo com sucesso na galeria do app!'), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        debugPrint('Erro ao salvar vídeo: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Erro ao salvar vídeo localmente.'), backgroundColor: Colors.red),
          );
        }
      }
    } else {
      try {
        await _controller!.startVideoRecording();
        setState(() => _isRecording = true);
      } catch (e) {
        debugPrint('Erro ao iniciar gravação: $e');
      }
    }
  }

  Widget _buildRecordBtn() {
    return GestureDetector(
      onTap: _toggleRecording,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: Colors.red,
            borderRadius: BorderRadius.circular(_isRecording ? 8 : 30),
          ),
          child: Icon(_isRecording ? Icons.stop : Icons.play_arrow, color: Colors.white, size: 30),
        ),
      ),
    );
  }

  Widget _buildBtn(IconData icon, String label, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 8),
          Text(label, style: GoogleFonts.inter(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
        ],
      ),
    );
  }
}
