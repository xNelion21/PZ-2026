package com.pz.pz.controller;

import com.pz.pz.dto.UserStatisticsResponseDto;
import com.pz.pz.security.CustomUserDetails;
import com.pz.pz.service.StatisticsService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/statistics")
@RequiredArgsConstructor
public class StatisticsController {

    private final StatisticsService statisticsService;

    @GetMapping
    public ResponseEntity<UserStatisticsResponseDto> getUserStatistics(
            @RequestParam(required = false) Integer year,
            @AuthenticationPrincipal CustomUserDetails currentUser) {
        UserStatisticsResponseDto stats = statisticsService.getUserStatistics(currentUser.getId(), year);
        return ResponseEntity.ok(stats);
    }
}
