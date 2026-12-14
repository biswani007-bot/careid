import { BadRequestException, ServiceUnavailableException } from '@nestjs/common';
import { NearbyHospitalsService } from '../application/services/nearby-hospitals.service';

describe('NearbyHospitalsService', () => {
  const originalEnv = process.env.GOOGLE_PLACES_API_KEY;
  const originalFetch = global.fetch;
  let service: NearbyHospitalsService;

  beforeEach(() => {
    service = new NearbyHospitalsService();
    delete process.env.GOOGLE_PLACES_API_KEY;
    delete process.env.GOOGLE_MAPS_SERVER_API_KEY;
  });

  afterEach(() => {
    if (originalEnv !== undefined) {
      process.env.GOOGLE_PLACES_API_KEY = originalEnv;
    } else {
      delete process.env.GOOGLE_PLACES_API_KEY;
    }
    global.fetch = originalFetch;
  });

  it('rejects invalid coordinates with 400 BadRequest', async () => {
    await expect(service.findNearbyHospitals('999', '0')).rejects.toThrow(
      BadRequestException,
    );
    await expect(service.findNearbyHospitals('12.9', '-200')).rejects.toThrow(
      BadRequestException,
    );
    await expect(
      service.findNearbyHospitals('12.9', '77.6', '100'),
    ).rejects.toThrow(BadRequestException);
  });

  it('throws 503 when GOOGLE_PLACES_API_KEY is not configured', async () => {
    await expect(service.findNearbyHospitals('12.97', '77.59')).rejects.toThrow(
      ServiceUnavailableException,
    );
  });

  it('normalizes Google Places results and sorts ascending by Haversine distance', async () => {
    process.env.GOOGLE_PLACES_API_KEY = 'test-key';
    global.fetch = jest.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        places: [
          {
            id: 'place-far',
            displayName: { text: 'Far Hospital' },
            location: { latitude: 12.99, longitude: 77.61 },
            formattedAddress: 'Far Road',
            currentOpeningHours: { openNow: true },
          },
          {
            id: 'place-near',
            displayName: { text: 'Near Hospital' },
            location: { latitude: 12.971, longitude: 77.591 },
            formattedAddress: 'Near Road',
          },
        ],
      }),
    }) as any;

    const result = await service.findNearbyHospitals('12.97', '77.59', '5000');
    expect(result.distanceType).toBe('STRAIGHT_LINE');
    expect(result.radiusMeters).toBe(5000);
    expect(result.hospitals).toHaveLength(2);
    expect(result.hospitals[0].placeId).toBe('place-near');
    expect(result.hospitals[0].openNow).toBeNull();
    expect(result.hospitals[1].placeId).toBe('place-far');
    expect(result.hospitals[1].openNow).toBe(true);
    expect(result.hospitals[0].distanceKm).toBeLessThan(
      result.hospitals[1].distanceKm,
    );
  });

  it('throws 503 when upstream Google Places request fails', async () => {
    process.env.GOOGLE_PLACES_API_KEY = 'test-key';
    global.fetch = jest.fn().mockResolvedValue({
      ok: false,
      status: 500,
    }) as any;

    await expect(service.findNearbyHospitals('12.97', '77.59')).rejects.toThrow(
      ServiceUnavailableException,
    );
  });
});
