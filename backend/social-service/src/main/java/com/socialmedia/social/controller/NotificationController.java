package com.socialmedia.social.controller;

import com.socialmedia.social.dto.NotificationResponse;
import com.socialmedia.social.service.NotificationService;
import io.swagger.v3.oas.annotations.Operation;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/notifications")
@RequiredArgsConstructor
public class NotificationController {

    private final NotificationService notificationService;

    @GetMapping
    @Operation(summary = "Get notifications for authenticated user")
    public ResponseEntity<Page<NotificationResponse>> getNotifications(@RequestAttribute("userId") Long userId,
                                                                        @RequestParam(defaultValue = "0") int page,
                                                                        @RequestParam(defaultValue = "20") int size) {
        Pageable pageable = PageRequest.of(page, size);
        Page<NotificationResponse> results = notificationService.getNotifications(userId, pageable);
        return ResponseEntity.ok(results);
    }
}
