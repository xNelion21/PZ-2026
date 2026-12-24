package com.pz.pz.dto;

import lombok.AllArgsConstructor;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

@Getter
@Setter
@AllArgsConstructor
@NoArgsConstructor
public class TransportStatisticsDto {
    private Double distanceKm;
    private Integer tripsCount;
}
