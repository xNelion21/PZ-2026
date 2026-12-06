package com.pz.pz.service;

import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;

@Service
public class GeocodingService {

    private final RestClient restClient = RestClient.builder()
            .baseUrl("https://nominatim.openstreetmap.org")
            .build();

    public String getCountryCode(Double latitude, Double longitude) {
        ApiResponse response = restClient.get()
                .uri("/reverse?lat={lat}&lon={lon}&format=json&zoom=3", latitude, longitude)
                .accept(MediaType.APPLICATION_JSON)
                .retrieve()
                .body(ApiResponse.class);

        if (response == null) {
            throw new IllegalArgumentException("Could not get country code for given coordinates");
        }

        return response.address.country_code.toUpperCase();
    }

    private record ApiResponse(Address address) {}
    private record Address(String country_code) {}
}
