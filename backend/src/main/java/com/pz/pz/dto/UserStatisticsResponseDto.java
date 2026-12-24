package com.pz.pz.dto;

import com.pz.pz.model.TransportType;
import lombok.AllArgsConstructor;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.util.List;
import java.util.Map;

@Getter
@Setter
@AllArgsConstructor
@NoArgsConstructor
public class UserStatisticsResponseDto {
    private Double totalDistanceKm;
    private Integer visitedCountriesCount;
    private Integer visitedPointsCount;
    private List<String> visitedCountryCodes;
    private Map<TransportType, TransportStatisticsDto> transportBreakdown;
}
