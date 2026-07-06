import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PrivacyService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Adicionar um contato confiável
  Future<void> addTrustedContact(String contactUid) async {
    final user = _auth.currentUser;
    if (user == null) return;

    await _firestore.collection('users').doc(user.uid).update({
      'trustedContacts': FieldValue.arrayUnion([contactUid])
    });
    
    // Opcional: Notificar o outro usuário ou adicionar reciprocidade dependendo da regra de negócio
  }

  // Remover um contato confiável
  Future<void> removeTrustedContact(String contactUid) async {
    final user = _auth.currentUser;
    if (user == null) return;

    await _firestore.collection('users').doc(user.uid).update({
      'trustedContacts': FieldValue.arrayRemove([contactUid])
    });
  }

  // Verificar se o usuário atual pode ver a localização de outro usuário
  Future<bool> canSeeLocation(String targetUid) async {
    final user = _auth.currentUser;
    if (user == null) return false;
    
    // Auto-visualização sempre permitida
    if (user.uid == targetUid) return true;

    final targetDoc = await _firestore.collection('users').doc(targetUid).get();
    if (!targetDoc.exists) return false;

    final List<dynamic> trustedContacts = targetDoc.data()?['trustedContacts'] ?? [];
    
    // Se o usuário atual está na lista de contatos confiáveis do alvo
    return trustedContacts.contains(user.uid);
  }

  // Alternar visibilidade global (opcional)
  Future<void> setLocationVisibility(bool isVisible) async {
    final user = _auth.currentUser;
    if (user == null) return;

    await _firestore.collection('users').doc(user.uid).update({
      'isLocationPublic': isVisible
    });
  }
}
