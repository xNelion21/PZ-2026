package com.pz.pz.service;

import com.pz.pz.dto.TransportStatisticsDto;
import com.pz.pz.dto.UserStatisticsResponseDto;
import com.pz.pz.model.*;
import com.pz.pz.repository.TripRepository;
import com.pz.pz.repository.UserRepository;
import jakarta.persistence.EntityNotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.*;

@Service
@RequiredArgsConstructor
public class StatisticsService {

    private static final double EARTH_RADIUS_KM = 6371.0;

    private final TripRepository tripRepository;
    private final UserRepository userRepository;

    @Transactional(readOnly = true)
    public UserStatisticsResponseDto getUserStatistics(Long userId, Integer year) {
        List<Trip> trips = fetchTrips(userId, year);

        double totalDistance = 0.0;
        int visitedPointsCount = 0;
        Set<String> uniqueCountryCodes = new TreeSet<>();

        Map<TransportType, Double> distanceByTransport = new EnumMap<>(TransportType.class);
        Map<TransportType, Integer> tripsCountByTransport = new EnumMap<>(TransportType.class);

        for (TransportType type : TransportType.values()) {
            distanceByTransport.put(type, 0.0);
            tripsCountByTransport.put(type, 0);
        }

        for (Trip trip : trips) {
            if (trip.getPoints() != null) {
                visitedPointsCount += trip.getPoints().size();
                for (TripPoint point : trip.getPoints()) {
                    String countryCode = point.getCountryCode();
                    if (countryCode != null && !countryCode.isBlank()) {
                        uniqueCountryCodes.add(countryCode);
                    }
                }
            }

            if (trip.getSegments() != null) {
                Set<TransportType> usedTransportsInTrip = EnumSet.noneOf(TransportType.class);

                for (TripSegment segment : trip.getSegments()) {
                    double segmentDistance = calculateHaversineDistanceKm(segment.getFromPoint(), segment.getToPoint());
                    totalDistance += segmentDistance;

                    TransportType type = segment.getTransportType();
                    if (type != null) {
                        distanceByTransport.merge(type, segmentDistance, Double::sum);
                        usedTransportsInTrip.add(type);
                    }
                }

                for (TransportType usedType : usedTransportsInTrip) {
                    tripsCountByTransport.merge(usedType, 1, Integer::sum);
                }
            }
        }

        Map<TransportType, TransportStatisticsDto> transportBreakdown = new EnumMap<>(TransportType.class);
        for (TransportType type : TransportType.values()) {
            transportBreakdown.put(
                    type,
                    new TransportStatisticsDto(
                            Math.round(distanceByTransport.get(type) * 100.0) / 100.0,
                            tripsCountByTransport.get(type)
                    )
            );
        }

        return new UserStatisticsResponseDto(
                Math.round(totalDistance * 100.0) / 100.0,
                uniqueCountryCodes.size(),
                visitedPointsCount,
                new ArrayList<>(uniqueCountryCodes),
                transportBreakdown
        );
    }

    @Transactional(readOnly = true)
    public UserStatisticsResponseDto getPublicUserStatistics(Long userId, Integer year) {
        User user = userRepository.findById(userId).orElseThrow(() -> new EntityNotFoundException("User not found with id: " + userId));

        if (!user.isPublic()) {
            throw new AccessDeniedException("User profile with id " + userId + " is not public");
        }

         return getUserStatistics(userId, year);
    }

    private double calculateHaversineDistanceKm(TripPoint from, TripPoint to) {
        if (from == null || to == null
                || from.getLatitude() == null || to.getLatitude() == null
                || from.getLongitude() == null || to.getLongitude() == null) {
            return 0.0;
        }

        double dLat = Math.toRadians(to.getLatitude() - from.getLatitude());
        double dLong = Math.toRadians(to.getLongitude() - from.getLongitude());
        double fromLat = Math.toRadians(from.getLatitude());
        double toLat = Math.toRadians(to.getLatitude());

        double a = Math.pow(Math.sin(dLat / 2), 2) + Math.cos(fromLat) * Math.cos(toLat) * Math.pow(Math.sin(dLong / 2), 2);
        double c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));

        return EARTH_RADIUS_KM * c;
    }

    private List<Trip> fetchTrips(Long userId, Integer year) {
        if (year != null) {
            LocalDate startOfYear = LocalDate.of(year, 1, 1);
            LocalDate endOfYear = LocalDate.of(year, 12, 31);
            return tripRepository.findAllByUserIdAndStartDateBetween(userId, startOfYear, endOfYear);
        }
        return tripRepository.findAllByUserId(userId);
    }
}
