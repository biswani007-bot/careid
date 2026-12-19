import '../../../core/network/api_client.dart';
import '../../appointments/data/appointments_repository.dart';

class PetService {
  static final PetService _instance = PetService._internal();
  factory PetService() => _instance;
  static PetService get instance => _instance;

  PetService._internal();

  final ApiClient _client = ApiClient.instance;

  Future<ApiResponse<List<Map<String, dynamic>>>> getPets() async {
    if (AppointmentsRepository.isTestMode) {
      return ApiResponse.success(200, [
        {
          'id': 'fcca2301-3f78-46bc-8e4f-066caf61c939',
          'name': 'Barnaby',
          'species': 'Dog',
          'breed': 'Golden Retriever',
          'gender': 'Male',
          'weight': 31.5,
          'vaccinations': 3,
          'isSynced': true,
        },
      ]);
    }
    final response = await _client.get('/pets');
    return _parseListResponse(response);
  }

  Future<ApiResponse<List<Map<String, dynamic>>>> getPetRecords(String petId) async {
    final response = await _client.get('/records?recipientType=PET&petId=${Uri.encodeQueryComponent(petId)}');
    return _parseListResponse(response);
  }

  Future<ApiResponse<Map<String, dynamic>>> getPetById(String petId) async {
    final response = await _client.get('/pets/${Uri.encodeComponent(petId)}');
    if (response.isSuccess) {
      dynamic payload = response.data;
      if (payload is Map && payload['data'] is Map) {
        payload = payload['data'];
      }
      if (payload is Map) {
        return ApiResponse.success(
          response.statusCode,
          Map<String, dynamic>.from(payload),
        );
      }
      return ApiResponse.error(
        response.statusCode,
        'Unexpected pet profile response',
        const {},
      );
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to load pet profile',
      const {},
    );
  }

  Future<ApiResponse<List<Map<String, dynamic>>>> getActiveSpecies() async {
    final response = await _client.get('/pets/species');
    return _parseListResponse(response);
  }

  static const int maxPhotoBytes = 5 * 1024 * 1024;

  static String? normalizePhotoMime(String? mimeType, String filename) {
    final mime = mimeType?.trim().toLowerCase() ?? '';
    if (mime == 'image/jpeg' || mime == 'image/jpg') return 'image/jpeg';
    if (mime == 'image/png') return 'image/png';
    if (mime == 'image/webp') return 'image/webp';
    final lower = filename.trim().toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return null;
  }

  /// Uploads or replaces a pet's profile photo via PUT /pets/:id/photo
  Future<ApiResponse<Map<String, dynamic>>> uploadPetPhoto(
    String petId, {
    required List<int> fileBytes,
    required String filename,
    String? mimeType,
  }) async {
    final trimmedId = petId.trim();
    if (trimmedId.isEmpty) {
      return ApiResponse.error(400, 'Pet ID is required.');
    }
    if (fileBytes.isEmpty) {
      return ApiResponse.error(400, 'Selected image is empty.');
    }
    if (fileBytes.length > maxPhotoBytes) {
      return ApiResponse.error(413, 'Pet photo must be 5 MiB or smaller.');
    }
    final resolvedMime = normalizePhotoMime(mimeType, filename);
    if (resolvedMime == null) {
      return ApiResponse.error(
        400,
        'Unsupported image format. Please choose a JPG, PNG, or WebP file.',
      );
    }

    final response = await _client.uploadMultipart(
      '/pets/${Uri.encodeComponent(trimmedId)}/photo',
      method: 'PUT',
      fileField: 'file',
      fileBytes: fileBytes,
      filename: filename,
      mimeType: resolvedMime,
    );

    if (response.isSuccess) {
      dynamic raw = response.data;
      if (raw is Map && raw['data'] is Map) {
        raw = raw['data'];
      }
      if (raw is Map) {
        return ApiResponse.success(
          response.statusCode,
          Map<String, dynamic>.from(raw),
        );
      }
      return ApiResponse.success(response.statusCode, {
        'id': trimmedId,
        'photoUrl': '/api/v1/pets/${Uri.encodeComponent(trimmedId)}/photo',
      });
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to upload pet photo',
      null,
      response.errorData ?? response.data,
    );
  }

  /// Removes a pet's profile photo via DELETE /pets/:id/photo
  Future<ApiResponse<Map<String, dynamic>>> deletePetPhoto(String petId) async {
    final trimmedId = petId.trim();
    if (trimmedId.isEmpty) {
      return ApiResponse.error(400, 'Pet ID is required.');
    }
    final response = await _client.delete(
      '/pets/${Uri.encodeComponent(trimmedId)}/photo',
    );
    if (response.isSuccess) {
      dynamic raw = response.data;
      if (raw is Map && raw['data'] is Map) {
        raw = raw['data'];
      }
      if (raw is Map) {
        return ApiResponse.success(
          response.statusCode,
          Map<String, dynamic>.from(raw),
        );
      }
      return ApiResponse.success(response.statusCode, {
        'id': trimmedId,
        'photoUrl': null,
      });
    }
    return ApiResponse.error(
      response.statusCode,
      response.errorMessage ?? 'Failed to remove pet photo',
      null,
      response.errorData ?? response.data,
    );
  }

  Future<ApiResponse<dynamic>> createPet({
    required String name,
    required String species,
    String? breed,
    String? gender,
    double? weight,
    String? notes,
  }) async {
    final body = <String, dynamic>{
      'name': name.trim(),
      'species': species.trim().toUpperCase(),
      if (breed != null && breed.trim().isNotEmpty) 'breed': breed.trim(),
      if (gender != null && gender.trim().isNotEmpty) 'gender': gender.trim().toUpperCase(),
      if (weight != null) 'weight': weight,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    };
    return await _client.post('/pets', body: body);
  }

  Future<ApiResponse<dynamic>> updatePet({
    required String petId,
    String? name,
    String? species,
    String? breed,
    String? gender,
    String? dob,
    double? weight,
    String? microchipId,
    String? notes,
  }) async {
    final body = <String, dynamic>{
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      if (species != null && species.trim().isNotEmpty)
        'species': species.trim().toUpperCase(),
      if (breed != null) 'breed': breed.trim(),
      if (gender != null && gender.trim().isNotEmpty)
        'gender': gender.trim().toUpperCase(),
      if (dob != null) 'dob': dob.trim(),
      if (weight != null) 'weight': weight,
      if (microchipId != null) 'microchipId': microchipId.trim(),
      if (notes != null) 'notes': notes.trim(),
    };
    return await _client.put('/pets/${Uri.encodeComponent(petId)}', body: body);
  }

  Future<ApiResponse<dynamic>> deletePet(String petId) async {
    final trimmedId = petId.trim();
    if (trimmedId.isEmpty) {
      return ApiResponse.error(400, 'Pet ID is required.');
    }
    return await _client.delete('/pets/${Uri.encodeComponent(trimmedId)}');
  }

  ApiResponse<List<Map<String, dynamic>>> _parseListResponse(ApiResponse<dynamic> response) {
    if (response.isSuccess) {
      dynamic list = response.data;
      if (list is Map) {
        if (list['data'] is Map && (list['data'] as Map)['data'] is List) {
          list = (list['data'] as Map)['data'];
        } else if (list['data'] is List) {
          list = list['data'];
        } else if (list['items'] is List) {
          list = list['items'];
        }
      }
      if (list is List) {
        final parsed = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        return ApiResponse.success(response.statusCode, parsed);
      }
      return ApiResponse.success(response.statusCode, []);
    }
    return ApiResponse.error(response.statusCode, response.errorMessage ?? 'Request failed', []);
  }
}
