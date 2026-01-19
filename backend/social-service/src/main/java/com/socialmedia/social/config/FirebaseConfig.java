package com.socialmedia.social.config;

import com.google.auth.oauth2.GoogleCredentials;
import com.google.firebase.FirebaseApp;
import com.google.firebase.FirebaseOptions;
import lombok.extern.slf4j.Slf4j;
import org.springframework.context.annotation.Configuration;

import java.io.FileInputStream;
import java.io.IOException;

/**
 * Firebase Configuration for Cloud Messaging
 * Initializes Firebase Admin SDK for sending push notifications
 */
@Configuration
@Slf4j
public class FirebaseConfig {

    public FirebaseConfig() {
        try {
            // Try to load Firebase service account key
            String keyPath = System.getenv("FIREBASE_KEY_PATH");
            
            if (keyPath != null && !keyPath.isEmpty()) {
                FileInputStream serviceAccount = new FileInputStream(keyPath);
                GoogleCredentials credentials = GoogleCredentials.fromStream(serviceAccount);
                
                FirebaseOptions options = FirebaseOptions.builder()
                        .setCredentials(credentials)
                        .build();
                
                if (FirebaseApp.getApps().isEmpty()) {
                    FirebaseApp.initializeApp(options);
                    log.info("[Firebase] ✅ Firebase Admin SDK initialized successfully");
                } else {
                    log.info("[Firebase] ℹ️ Firebase Admin SDK already initialized");
                }
            } else {
                log.warn("[Firebase] ⚠️ FIREBASE_KEY_PATH environment variable not set. Firebase push notifications disabled.");
                log.warn("[Firebase] Set FIREBASE_KEY_PATH to your serviceAccountKey.json path to enable push notifications.");
            }
        } catch (IOException e) {
            log.error("[Firebase] ❌ Error initializing Firebase Admin SDK: {}", e.getMessage());
            log.error("[Firebase] Push notifications will not work. Ensure FIREBASE_KEY_PATH is set correctly.");
        }
    }
}
