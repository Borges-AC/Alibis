import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/storage_service.dart';
import '../services/privacy_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final User? _user = FirebaseAuth.instance.currentUser;
  late String _currentName;
  late String _currentEmail;
  String? _photoUrl;
  String? _trackedDeviceId;
  bool _isLoading = false;
  
  @override
  void initState() {
    super.initState();
    _currentName = _user?.displayName ?? 'Usuário';
    _currentEmail = _user?.email ?? 'E-mail não disponível';
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    if (_user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(_user.uid).get();
      if (doc.exists) {
        final data = doc.data()!;
        setState(() {
          _trackedDeviceId = data['trackedDeviceId'];
          _photoUrl = data['photoUrl'];
          if (data.containsKey('nome')) _currentName = data['nome'];
        });
      }
    }
  }

  // --- FUNÇÕES DE PERFIL E RASTREAMENTO ---

  Future<void> _updateProfile(String newName) async {
    setState(() => _isLoading = true);
    try {
      await _user?.updateDisplayName(newName);
      if (_user != null) {
        await FirebaseFirestore.instance.collection('users').doc(_user.uid).update({'nome': newName});
      }
      setState(() => _currentName = newName);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Perfil atualizado!'), backgroundColor: Colors.green));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAndUploadPhoto() async {
    setState(() => _isLoading = true);
    try {
      final url = await StorageService().pickAndUploadProfilePhoto();
      if (url != null) setState(() => _photoUrl = url);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updateTrackedDeviceId(String newId) async {
    setState(() => _isLoading = true);
    try {
      if (_user != null) {
        await FirebaseFirestore.instance.collection('users').doc(_user.uid).set({
          'trackedDeviceId': newId,
        }, SetOptions(merge: true));
        setState(() => _trackedDeviceId = newId);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ID atualizado!'), backgroundColor: Colors.green));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- SEGURANÇA E AUTENTICAÇÃO ---

  Future<bool> _reauthenticate() async {
    final passwordController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('RE-AUTENTICAÇÃO', style: GoogleFonts.shareTech()),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Senha Atual', prefixIcon: Icon(Icons.lock)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCELAR')),
          ElevatedButton(
            onPressed: () async {
              try {
                final credential = EmailAuthProvider.credential(email: _user!.email!, password: passwordController.text);
                await _user.reauthenticateWithCredential(credential);
                if (context.mounted) Navigator.pop(context, true);
              } catch (e) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Senha incorreta!'), backgroundColor: Colors.red));
              }
            },
            child: const Text('CONFIRMAR'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  // --- WIDGETS DE CONSTRUÇÃO ---

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('AJUSTES', style: GoogleFonts.shareTech(letterSpacing: 2)),
        centerTitle: true,
      ),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Card de Perfil
              Card(
                elevation: 0,
                color: colorScheme.surfaceContainer,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                child: ListTile(
                  leading: GestureDetector(
                    onTap: () => _showExpandedPhoto(_photoUrl, _currentName),
                    child: CircleAvatar(
                      backgroundImage: (_photoUrl != null && _photoUrl!.isNotEmpty) ? NetworkImage(_photoUrl!) : null,
                      child: (_photoUrl == null) ? const Icon(Icons.person) : null,
                    ),
                  ),
                  title: Text(_currentName, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(_currentEmail),
                  trailing: IconButton(icon: const Icon(Icons.edit), onPressed: _showEditProfileDialog),
                ),
              ),
              
              const SizedBox(height: 24),
              Text('SEGURANÇA', style: GoogleFonts.shareTech(color: colorScheme.primary, fontSize: 14)),
              ListTile(leading: const Icon(Icons.lock_outline), title: const Text('Alterar Senha'), onTap: _showChangePasswordDialog),
              ListTile(leading: const Icon(Icons.email_outlined), title: const Text('Alterar E-mail'), onTap: _showChangeEmailDialog),
              ListTile(leading: const Icon(Icons.logout, color: Colors.orange), title: const Text('Sair da Conta'), onTap: () => FirebaseAuth.instance.signOut()),

              const SizedBox(height: 24),
              Text('RASTREAMENTO', style: GoogleFonts.shareTech(color: colorScheme.primary, fontSize: 14)),
              ListTile(
                leading: const Icon(Icons.fingerprint),
                title: const Text('Meu ID de Rastreamento'),
                subtitle: Text(_user?.uid ?? ''),
                trailing: IconButton(icon: const Icon(Icons.copy, size: 20), onPressed: () => Clipboard.setData(ClipboardData(text: _user!.uid))),
              ),
              ListTile(leading: const Icon(Icons.gps_fixed), title: const Text('Dispositivo Rastreado'), subtitle: Text(_trackedDeviceId ?? 'Não configurado'), onTap: _showEditTrackedIdDialog),

              const SizedBox(height: 24),
              Text('CONTATOS CONFIÁVEIS (PRIVACIDADE)', style: GoogleFonts.shareTech(color: colorScheme.primary, fontSize: 14)),
              _buildTrustedContactsList(),

              const SizedBox(height: 24),
              Text('TODOS USUÁRIOS CADASTRADOS', style: GoogleFonts.shareTech(color: colorScheme.primary, fontSize: 14)),
              const Text('Clique na foto para ampliar ou no escudo para confiar', style: TextStyle(fontSize: 10, color: Colors.grey)),
              const SizedBox(height: 8),
              _buildAllUsersSection(),

              const Divider(height: 40),
              ListTile(
                leading: const Icon(Icons.delete_forever, color: Colors.red),
                title: const Text('Excluir minha conta', style: TextStyle(color: Colors.red)),
                onTap: _confirmDeleteAccount,
              ),
            ],
          ),
    );
  }

  // --- SEÇÃO DE LISTAGEM DE USUÁRIOS (COM FOTO AMPLIÁVEL) ---

  Widget _buildAllUsersSection() {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('users').doc(_user?.uid).snapshots(),
      builder: (context, currentUserDoc) {
        // Obtemos a lista de confiáveis do usuário atual para comparar
        final userData = currentUserDoc.data?.data() as Map<String, dynamic>?;
        final List<dynamic> trustedList = userData != null && userData.containsKey('trustedContacts') 
            ? userData['trustedContacts'] 
            : [];

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance.collection('users').snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) return const Text('Erro ao carregar lista.', style: TextStyle(color: Colors.red, fontSize: 12));
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            
            final users = snapshot.data!.docs.where((d) => d.id != _user?.uid).toList();
            
            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: users.length,
              itemBuilder: (context, index) {
                final data = users[index].data() as Map<String, dynamic>;
                final String uid = users[index].id;
                final String email = data['email'] ?? 'E-mail oculto';
                final String name = data['nome'] ?? (email.contains('@') ? email.split('@')[0] : 'Usuário: ${uid.substring(0, 4)}');
                final String? photoUrl = data['photoUrl'];
                final bool isAlreadyTrusted = trustedList.contains(uid);

                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: GestureDetector(
                    onTap: () => _showExpandedPhoto(photoUrl, name),
                    child: CircleAvatar(
                      radius: 20,
                      backgroundImage: (photoUrl != null && photoUrl.isNotEmpty) ? NetworkImage(photoUrl) : null,
                      child: (photoUrl == null || photoUrl.isEmpty) ? const Icon(Icons.person, size: 20) : null,
                    ),
                  ),
                  title: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                  subtitle: Text(email, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  trailing: IconButton(
                    icon: Icon(
                      isAlreadyTrusted ? Icons.verified_user : Icons.security, 
                      size: 20, 
                      color: isAlreadyTrusted ? Colors.green : Colors.grey
                    ),
                    onPressed: () {
                      if (isAlreadyTrusted) {
                        PrivacyService().removeTrustedContact(uid);
                      } else {
                        PrivacyService().addTrustedContact(uid);
                      }
                    },
                  ),
                );
              },
            );
          },
        );
      }
    );
  }

  void _showExpandedPhoto(String? url, String name) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black.withOpacity(0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              title: Text(name, style: GoogleFonts.shareTech(color: Colors.white)),
              leading: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context)),
            ),
            InteractiveViewer(
              child: (url != null && url.isNotEmpty)
                ? Image.network(url, fit: BoxFit.contain)
                : const Icon(Icons.person, size: 200, color: Colors.white54),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // --- OUTROS WIDGETS AUXILIARES ---

  Widget _buildTrustedContactsList() {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('users').doc(_user?.uid).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || !snapshot.data!.exists) return const SizedBox.shrink();
        
        final data = snapshot.data!.data() as Map<String, dynamic>?;
        final List<dynamic> trustedUids = data?['trustedContacts'] ?? [];
        
        if (trustedUids.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8.0),
            child: Text('Nenhum contato confiável adicionado.', style: TextStyle(fontSize: 12, color: Colors.grey)),
          );
        }

        // Carregamento otimizado: Busca todos os detalhes de uma vez só
        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .where(FieldPath.documentId, whereIn: trustedUids)
              .snapshots(),
          builder: (context, usersSnap) {
            if (usersSnap.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(8.0),
                child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
              );
            }

            final docs = usersSnap.data?.docs ?? [];

            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final userData = docs[index].data() as Map<String, dynamic>;
                final String uid = docs[index].id;
                final String email = userData['email'] ?? 'E-mail privado';
                final String name = userData['nome'] ?? (email.contains('@') ? email.split('@')[0] : 'Usuário $index');
                final String? photoUrl = userData['photoUrl'];

                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundImage: (photoUrl != null && photoUrl.isNotEmpty) ? NetworkImage(photoUrl) : null,
                    child: (photoUrl == null || photoUrl.isEmpty) ? const Icon(Icons.person, size: 15) : null,
                  ),
                  title: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  subtitle: Text(email, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                  trailing: IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 18, color: Colors.redAccent),
                    onPressed: () => PrivacyService().removeTrustedContact(uid),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  // --- DIÁLOGOS RESTAURADOS ---

  void _showEditProfileDialog() {
    final controller = TextEditingController(text: _currentName);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('EDITAR PERFIL', style: GoogleFonts.shareTech()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: controller, decoration: const InputDecoration(labelText: 'Nome Completo')),
            const SizedBox(height: 10),
            ElevatedButton.icon(onPressed: _pickAndUploadPhoto, icon: const Icon(Icons.camera_alt), label: const Text('ALTERAR FOTO')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
          ElevatedButton(onPressed: () { _updateProfile(controller.text); Navigator.pop(context); }, child: const Text('SALVAR')),
        ],
      ),
    );
  }

  void _showEditTrackedIdDialog() {
    final controller = TextEditingController(text: _trackedDeviceId);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('DISPOSITIVO RASTREADO', style: GoogleFonts.shareTech()),
        content: TextField(controller: controller, decoration: const InputDecoration(labelText: 'UID do Dispositivo')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
          ElevatedButton(onPressed: () { _updateTrackedDeviceId(controller.text.trim()); Navigator.pop(context); }, child: const Text('SALVAR')),
        ],
      ),
    );
  }

  void _showChangeEmailDialog() {
    final controller = TextEditingController(text: _currentEmail);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('ALTERAR E-MAIL', style: GoogleFonts.shareTech()),
        content: TextField(controller: controller, decoration: const InputDecoration(labelText: 'Novo E-mail')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
          ElevatedButton(onPressed: () async {
            if (await _reauthenticate()) {
              await _user?.verifyBeforeUpdateEmail(controller.text.trim());
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Verifique seu novo e-mail para confirmar.')));
            }
          }, child: const Text('ALTERAR')),
        ],
      ),
    );
  }

  void _showChangePasswordDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('ALTERAR SENHA', style: GoogleFonts.shareTech()),
        content: TextField(controller: controller, obscureText: true, decoration: const InputDecoration(labelText: 'Nova Senha')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
          ElevatedButton(onPressed: () async {
            if (await _reauthenticate()) {
              await _user?.updatePassword(controller.text);
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Senha alterada!')));
            }
          }, child: const Text('ALTERAR')),
        ],
      ),
    );
  }

  void _confirmDeleteAccount() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('EXCLUIR CONTA?'),
        content: const Text('Esta ação é permanente e removerá todos os seus dados.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              if (await _reauthenticate()) {
                await _user?.delete();
                if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
              }
            },
            child: const Text('EXCLUIR', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
