"use strict";
var __decorate = (this && this.__decorate) || function (decorators, target, key, desc) {
    var c = arguments.length, r = c < 3 ? target : desc === null ? desc = Object.getOwnPropertyDescriptor(target, key) : desc, d;
    if (typeof Reflect === "object" && typeof Reflect.decorate === "function") r = Reflect.decorate(decorators, target, key, desc);
    else for (var i = decorators.length - 1; i >= 0; i--) if (d = decorators[i]) r = (c < 3 ? d(r) : c > 3 ? d(target, key, r) : d(target, key)) || r;
    return c > 3 && r && Object.defineProperty(target, key, r), r;
};
var __metadata = (this && this.__metadata) || function (k, v) {
    if (typeof Reflect === "object" && typeof Reflect.metadata === "function") return Reflect.metadata(k, v);
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.ClinicalPracticeTypeDetailDto = exports.ClinicalPracticeTypeCountsDto = exports.QueryClinicalPracticeTypesDto = exports.UpdateClinicalPracticeTypeStatusDto = exports.UpdateClinicalPracticeTypeDto = exports.CreateClinicalPracticeTypeDto = void 0;
const swagger_1 = require("@nestjs/swagger");
const class_validator_1 = require("class-validator");
const class_transformer_1 = require("class-transformer");
const client_1 = require("@prisma/client");
class CreateClinicalPracticeTypeDto {
}
exports.CreateClinicalPracticeTypeDto = CreateClinicalPracticeTypeDto;
__decorate([
    (0, swagger_1.ApiProperty)({
        example: 'DENTAL_CLINIC',
        description: 'Unique uppercase identifier code for the clinical practice type',
    }),
    (0, class_validator_1.IsNotEmpty)(),
    (0, class_validator_1.IsString)(),
    (0, class_validator_1.Matches)(/^[A-Z0-9_]+$/, {
        message: 'Code must contain only uppercase alphanumeric characters and underscores',
    }),
    __metadata("design:type", String)
], CreateClinicalPracticeTypeDto.prototype, "code", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        example: 'Dental Medicine',
        description: 'User-facing display name of the clinical practice type',
    }),
    (0, class_transformer_1.Transform)(({ value }) => (typeof value === 'string' ? value.trim() : value)),
    (0, class_validator_1.IsNotEmpty)({ message: 'Display name cannot be empty or whitespace' }),
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], CreateClinicalPracticeTypeDto.prototype, "displayName", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        example: 'Clinical dentistry, oral healthcare, and maxillofacial surgery',
        description: 'Detailed description of the clinical practice type',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], CreateClinicalPracticeTypeDto.prototype, "description", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        enum: client_1.ClinicalAuthorizationScope,
        default: client_1.ClinicalAuthorizationScope.UNMAPPED,
        description: 'Clinical authorization mapping scope determining platform access boundary',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsEnum)(client_1.ClinicalAuthorizationScope),
    __metadata("design:type", String)
], CreateClinicalPracticeTypeDto.prototype, "clinicalAuthorizationMapping", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        enum: client_1.GovernanceStatus,
        default: client_1.GovernanceStatus.ACTIVE,
        description: 'Governance status of the practice type',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsEnum)(client_1.GovernanceStatus),
    __metadata("design:type", String)
], CreateClinicalPracticeTypeDto.prototype, "status", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        default: 0,
        description: 'Sort ordering for display in select lists and dropdowns',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_transformer_1.Type)(() => Number),
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(0),
    __metadata("design:type", Number)
], CreateClinicalPracticeTypeDto.prototype, "sortOrder", void 0);
class UpdateClinicalPracticeTypeDto {
}
exports.UpdateClinicalPracticeTypeDto = UpdateClinicalPracticeTypeDto;
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        example: 'Human Healthcare (Primary)',
        description: 'Updated display name',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_transformer_1.Transform)(({ value }) => (typeof value === 'string' ? value.trim() : value)),
    (0, class_validator_1.IsNotEmpty)({ message: 'Display name cannot be empty or whitespace' }),
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], UpdateClinicalPracticeTypeDto.prototype, "displayName", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        example: 'Updated description of healthcare services',
        description: 'Updated description',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], UpdateClinicalPracticeTypeDto.prototype, "description", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        enum: client_1.GovernanceStatus,
        description: 'Updated governance status',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsEnum)(client_1.GovernanceStatus),
    __metadata("design:type", String)
], UpdateClinicalPracticeTypeDto.prototype, "status", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        enum: client_1.ClinicalAuthorizationScope,
        description: 'Updated clinical authorization mapping (immutable for canonical types)',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsEnum)(client_1.ClinicalAuthorizationScope),
    __metadata("design:type", String)
], UpdateClinicalPracticeTypeDto.prototype, "clinicalAuthorizationMapping", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        description: 'Sort ordering for UI dropdown display',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_transformer_1.Type)(() => Number),
    (0, class_validator_1.IsInt)(),
    (0, class_validator_1.Min)(0),
    __metadata("design:type", Number)
], UpdateClinicalPracticeTypeDto.prototype, "sortOrder", void 0);
class UpdateClinicalPracticeTypeStatusDto {
}
exports.UpdateClinicalPracticeTypeStatusDto = UpdateClinicalPracticeTypeStatusDto;
__decorate([
    (0, swagger_1.ApiProperty)({
        enum: client_1.GovernanceStatus,
        description: 'Target governance status (ACTIVE or INACTIVE)',
    }),
    (0, class_validator_1.IsNotEmpty)(),
    (0, class_validator_1.IsEnum)(client_1.GovernanceStatus),
    __metadata("design:type", String)
], UpdateClinicalPracticeTypeStatusDto.prototype, "status", void 0);
class QueryClinicalPracticeTypesDto {
}
exports.QueryClinicalPracticeTypesDto = QueryClinicalPracticeTypesDto;
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        description: 'Search filter on code or displayName',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsString)(),
    __metadata("design:type", String)
], QueryClinicalPracticeTypesDto.prototype, "search", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        enum: client_1.GovernanceStatus,
        description: 'Filter by governance status',
    }),
    (0, class_validator_1.IsOptional)(),
    (0, class_validator_1.IsEnum)(client_1.GovernanceStatus),
    __metadata("design:type", String)
], QueryClinicalPracticeTypesDto.prototype, "status", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({
        required: false,
        description: 'Include inactive records in query results',
    }),
    (0, class_validator_1.IsOptional)(),
    __metadata("design:type", Object)
], QueryClinicalPracticeTypesDto.prototype, "includeInactive", void 0);
class ClinicalPracticeTypeCountsDto {
}
exports.ClinicalPracticeTypeCountsDto = ClinicalPracticeTypeCountsDto;
__decorate([
    (0, swagger_1.ApiProperty)({ example: 23, description: 'Number of active doctors assigned to this practice type' }),
    __metadata("design:type", Number)
], ClinicalPracticeTypeCountsDto.prototype, "doctors", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ example: 12, description: 'Number of master specialty items mapped to this practice type' }),
    __metadata("design:type", Number)
], ClinicalPracticeTypeCountsDto.prototype, "specialties", void 0);
class ClinicalPracticeTypeDetailDto {
}
exports.ClinicalPracticeTypeDetailDto = ClinicalPracticeTypeDetailDto;
__decorate([
    (0, swagger_1.ApiProperty)(),
    __metadata("design:type", String)
], ClinicalPracticeTypeDetailDto.prototype, "id", void 0);
__decorate([
    (0, swagger_1.ApiProperty)(),
    __metadata("design:type", String)
], ClinicalPracticeTypeDetailDto.prototype, "code", void 0);
__decorate([
    (0, swagger_1.ApiProperty)(),
    __metadata("design:type", String)
], ClinicalPracticeTypeDetailDto.prototype, "displayName", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ nullable: true }),
    __metadata("design:type", Object)
], ClinicalPracticeTypeDetailDto.prototype, "description", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ enum: client_1.GovernanceStatus }),
    __metadata("design:type", String)
], ClinicalPracticeTypeDetailDto.prototype, "status", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ enum: client_1.ClinicalAuthorizationScope }),
    __metadata("design:type", String)
], ClinicalPracticeTypeDetailDto.prototype, "clinicalAuthorizationMapping", void 0);
__decorate([
    (0, swagger_1.ApiProperty)(),
    __metadata("design:type", Boolean)
], ClinicalPracticeTypeDetailDto.prototype, "isCanonical", void 0);
__decorate([
    (0, swagger_1.ApiProperty)(),
    __metadata("design:type", Number)
], ClinicalPracticeTypeDetailDto.prototype, "sortOrder", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ nullable: true }),
    __metadata("design:type", Object)
], ClinicalPracticeTypeDetailDto.prototype, "createdBy", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ nullable: true }),
    __metadata("design:type", Object)
], ClinicalPracticeTypeDetailDto.prototype, "updatedBy", void 0);
__decorate([
    (0, swagger_1.ApiProperty)(),
    __metadata("design:type", Boolean)
], ClinicalPracticeTypeDetailDto.prototype, "isDeleted", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ nullable: true }),
    __metadata("design:type", Object)
], ClinicalPracticeTypeDetailDto.prototype, "deletedAt", void 0);
__decorate([
    (0, swagger_1.ApiProperty)(),
    __metadata("design:type", String)
], ClinicalPracticeTypeDetailDto.prototype, "createdAt", void 0);
__decorate([
    (0, swagger_1.ApiProperty)(),
    __metadata("design:type", String)
], ClinicalPracticeTypeDetailDto.prototype, "updatedAt", void 0);
__decorate([
    (0, swagger_1.ApiProperty)({ type: ClinicalPracticeTypeCountsDto, required: false }),
    __metadata("design:type", ClinicalPracticeTypeCountsDto)
], ClinicalPracticeTypeDetailDto.prototype, "_count", void 0);
//# sourceMappingURL=clinical-practice-type.dto.js.map