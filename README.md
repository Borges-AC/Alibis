# alibis

Project mobile Alibis.

## Acesso administrativo

A galeria de evidências e as regras do Firestore exigem a custom claim
`admin: true` no token do Firebase Authentication. Configure essa claim para
os usuários administradores com o Firebase Admin SDK em um ambiente confiável;
nunca configure claims administrativas no cliente. Depois de alterar a claim,
o usuário deve renovar o token (por exemplo, sair e entrar novamente).

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
