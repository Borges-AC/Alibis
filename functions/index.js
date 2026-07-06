const functions = require('firebase-functions');
const admin = require('firebase-admin');
admin.initializeApp();

exports.onSosStatusChange = functions.firestore
    .document('users/{userId}')
    .onUpdate(async (change, context) => {
        const newValue = change.after.data();
        const previousValue = change.before.data();

        // Se o SOS foi ativado agora
        if (newValue.is_sos_active === true && previousValue.is_sos_active === false) {
            const userName = newValue.nome || 'Um usuário';
            const userId = context.params.userId;
            const trustedContacts = newValue.trustedContacts || [];

            if (trustedContacts.length === 0) {
                console.log(`SOS ativado para ${userId}, mas não há contatos confiáveis.`);
                return null;
            }

            // Buscar tokens FCM dos contatos confiáveis
            const tokens = [];
            const contactsSnapshots = await Promise.all(
                trustedContacts.map(contactId =>
                    admin.firestore().collection('users').doc(contactId).get()
                )
            );

            contactsSnapshots.forEach(doc => {
                if (doc.exists) {
                    const data = doc.data();
                    if (data.fcmToken) {
                        tokens.push(data.fcmToken);
                    }
                }
            });

            if (tokens.length === 0) {
                console.log('Nenhum token FCM encontrado para os contatos confiáveis.');
                return null;
            }

            const message = {
                notification: {
                    title: '🚨 ALERTA DE SOS!',
                    body: `${userName} ativou o modo de emergência. Toque para ver a localização.`,
                },
                data: {
                    click_action: 'FLUTTER_NOTIFICATION_CLICK',
                    userId: userId,
                    type: 'SOS_ALERT',
                    latitude: String(newValue.latitude),
                    longitude: String(newValue.longitude),
                },
                tokens: tokens,
            };

            try {
                const response = await admin.messaging().sendEachForMulticast(message);
                console.log(`${response.successCount} notificações enviadas com sucesso.`);
            } catch (error) {
                console.error('Erro ao enviar notificações:', error);
            }
        }
        return null;
    });
