package com.pz.pz.controller;

import com.pz.pz.dto.TripSummaryResponseDto;
import com.pz.pz.dto.UserStatisticsResponseDto;
import com.pz.pz.service.StatisticsService;
import com.pz.pz.service.TripService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/users")
@RequiredArgsConstructor
public class UserController {

    private final TripService tripService;
    private final StatisticsService statisticsService;

    @GetMapping("/{userId}/trips")
    public ResponseEntity<List<TripSummaryResponseDto>> getPublicUserTrips(@PathVariable Long userId) {
        List<TripSummaryResponseDto> trips = tripService.getPublicUserTrips(userId);
        return ResponseEntity.ok(trips);
    }

    @GetMapping("/{userId}/statistics")
    public ResponseEntity<UserStatisticsResponseDto> getPublicUserStatistics(
            @PathVariable Long userId,
            @RequestParam(required = false ) Integer year) {
        UserStatisticsResponseDto stats = statisticsService.getPublicUserStatistics(userId, year);
        return ResponseEntity.ok(stats);
    }
}
