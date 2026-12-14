import {
  BadRequestException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';

export interface NearbyHospitalDto {
  placeId: string;
  name: string;
  latitude: number;
  longitude: number;
  address: string | null;
  openNow: boolean | null;
  distanceKm: number;
}

export interface NearbyHospitalsResponseDto {
  hospitals: NearbyHospitalDto[];
  radiusMeters: number;
  distanceType: 'STRAIGHT_LINE';
}

@Injectable()
export class NearbyHospitalsService {
  private static readonly PLACES_SEARCH_URL =
    'https://places.googleapis.com/v1/places:searchNearby';

  static haversineDistanceKm(
    lat1: number,
    lng1: number,
    lat2: number,
    lng2: number,
  ): number {
    const toRad = (deg: number) => (deg * Math.PI) / 180;
    const earthRadiusKm = 6371.0;
    const dLat = toRad(lat2 - lat1);
    const dLng = toRad(lng2 - lng1);
    const a =
      Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(toRad(lat1)) *
        Math.cos(toRad(lat2)) *
        Math.sin(dLng / 2) *
        Math.sin(dLng / 2);
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return Math.round(earthRadiusKm * c * 100) / 100;
  }

  private parseAndValidate(
    latRaw: string | number,
    lngRaw: string | number,
    radiusRaw?: string | number,
  ): { lat: number; lng: number; radiusMeters: number } {
    const lat = Number(latRaw);
    const lng = Number(lngRaw);
    if (!Number.isFinite(lat) || lat < -90 || lat > 90) {
      throw new BadRequestException('Invalid latitude value.');
    }
    if (!Number.isFinite(lng) || lng < -180 || lng > 180) {
      throw new BadRequestException('Invalid longitude value.');
    }
    const radiusMeters =
      radiusRaw === undefined || radiusRaw === ''
        ? 5000
        : Number(radiusRaw);
    if (
      !Number.isFinite(radiusMeters) ||
      radiusMeters < 500 ||
      radiusMeters > 25000
    ) {
      throw new BadRequestException(
        'Radius must be between 500 and 25000 meters.',
      );
    }
    return { lat, lng, radiusMeters };
  }

  async findNearbyHospitals(
    latRaw: string | number,
    lngRaw: string | number,
    radiusRaw?: string | number,
  ): Promise<NearbyHospitalsResponseDto> {
    const { lat, lng, radiusMeters } = this.parseAndValidate(
      latRaw,
      lngRaw,
      radiusRaw,
    );

    const apiKey = (
      process.env.GOOGLE_PLACES_API_KEY ||
      process.env.GOOGLE_MAPS_SERVER_API_KEY ||
      ''
    ).trim();

    if (!apiKey) {
      throw new ServiceUnavailableException(
        'Nearby hospital search is not configured on this server (missing GOOGLE_PLACES_API_KEY).',
      );
    }

    let response: Response;
    try {
      response = await fetch(NearbyHospitalsService.PLACES_SEARCH_URL, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Key': apiKey,
          'X-Goog-FieldMask':
            'places.id,places.displayName,places.location,places.formattedAddress,places.currentOpeningHours.openNow',
        },
        body: JSON.stringify({
          includedTypes: ['hospital'],
          maxResultCount: 15,
          locationRestriction: {
            circle: {
              center: { latitude: lat, longitude: lng },
              radius: radiusMeters,
            },
          },
        }),
      });
    } catch {
      throw new ServiceUnavailableException(
        'Unable to reach Google Places service.',
      );
    }

    if (!response.ok) {
      throw new ServiceUnavailableException(
        'Google Places service returned an error.',
      );
    }

    const payload: any = await response.json();
    const rawPlaces: any[] = Array.isArray(payload?.places)
      ? payload.places
      : [];

    const hospitals: NearbyHospitalDto[] = rawPlaces
      .filter(
        (p) =>
          p?.id &&
          p?.displayName?.text &&
          typeof p?.location?.latitude === 'number' &&
          typeof p?.location?.longitude === 'number',
      )
      .map((p) => ({
        placeId: String(p.id),
        name: String(p.displayName.text),
        latitude: p.location.latitude,
        longitude: p.location.longitude,
        address: p.formattedAddress ? String(p.formattedAddress) : null,
        openNow:
          typeof p?.currentOpeningHours?.openNow === 'boolean'
            ? p.currentOpeningHours.openNow
            : null,
        distanceKm: NearbyHospitalsService.haversineDistanceKm(
          lat,
          lng,
          p.location.latitude,
          p.location.longitude,
        ),
      }))
      .sort((a, b) => a.distanceKm - b.distanceKm);

    return {
      hospitals,
      radiusMeters,
      distanceType: 'STRAIGHT_LINE',
    };
  }
}
