import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';

class LocationService {
  StreamSubscription<Position>? _positionStreamSubscription;

  Future<void> startTracking() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Test if location services are enabled.
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return Future.error('Location services are disabled.');
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return Future.error('Location permissions are denied');
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      return Future.error(
        'Location permissions are permanently denied, we cannot request permissions.');
    } 

    _positionStreamSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10, // Updates every 10 meters
      ),
    ).listen((Position position) {
      _updateLocationInFirestore(position);
    });
  }

  void stopTracking() {
    _positionStreamSubscription?.cancel();
  }

  Future<void> _updateLocationInFirestore(Position position) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'latitude': position.latitude,
          'longitude': position.longitude,
          'last_location': GeoPoint(position.latitude, position.longitude),
          'last_update': FieldValue.serverTimestamp(),
          'lastUpdate': FieldValue.serverTimestamp(), // Adicionado para consistência com o FullMapScreen
        }, SetOptions(merge: true));
        debugPrint('Localização atualizada: ${position.latitude}, ${position.longitude}');
      } catch (e) {
        debugPrint('Erro ao atualizar localização: $e');
      }
    }
  }

  Future<void> setSosStatus(bool isActive) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'is_sos_active': isActive,
      }, SetOptions(merge: true));
    }
  }
}
