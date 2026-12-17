"use strict";
var __decorate = (this && this.__decorate) || function (decorators, target, key, desc) {
    var c = arguments.length, r = c < 3 ? target : desc === null ? desc = Object.getOwnPropertyDescriptor(target, key) : desc, d;
    if (typeof Reflect === "object" && typeof Reflect.decorate === "function") r = Reflect.decorate(decorators, target, key, desc);
    else for (var i = decorators.length - 1; i >= 0; i--) if (d = decorators[i]) r = (c < 3 ? d(r) : c > 3 ? d(target, key, r) : d(target, key)) || r;
    return c > 3 && r && Object.defineProperty(target, key, r), r;
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.AuthModule = void 0;
const common_1 = require("@nestjs/common");
const jwt_1 = require("@nestjs/jwt");
const passport_1 = require("@nestjs/passport");
const config_1 = require("@nestjs/config");
const auth_controller_1 = require("./presentation/controllers/auth.controller");
const test_inbox_controller_1 = require("./presentation/controllers/test-inbox.controller");
const auth_service_1 = require("./application/use-cases/auth.service");
const auth_repository_1 = require("./infrastructure/database/auth.repository");
const jwt_strategy_1 = require("./infrastructure/validators/jwt.strategy");
const auth_rate_limiter_service_1 = require("./infrastructure/services/auth-rate-limiter.service");
const sms_gateway_service_1 = require("../notifications/infrastructure/sms-gateway.service");
const database_module_1 = require("../../database/database.module");
let AuthModule = class AuthModule {
};
exports.AuthModule = AuthModule;
exports.AuthModule = AuthModule = __decorate([
    (0, common_1.Module)({
        imports: [
            database_module_1.DatabaseModule,
            passport_1.PassportModule.register({ defaultStrategy: 'jwt' }),
            jwt_1.JwtModule.registerAsync({
                imports: [config_1.ConfigModule],
                inject: [config_1.ConfigService],
                useFactory: (configService) => ({
                    secret: configService.get('JWT_SECRET') || 'hvapi_default_secret_key',
                    signOptions: {
                        expiresIn: (configService.get('JWT_EXPIRATION') || '15m'),
                    },
                }),
            }),
        ],
        controllers: [auth_controller_1.AuthController, test_inbox_controller_1.TestInboxController],
        providers: [
            auth_service_1.AuthService,
            jwt_strategy_1.JwtStrategy,
            auth_rate_limiter_service_1.AuthRateLimiterService,
            sms_gateway_service_1.SmsGatewayService,
            {
                provide: 'IAuthRepository',
                useClass: auth_repository_1.AuthRepository,
            },
        ],
        exports: [auth_service_1.AuthService, jwt_strategy_1.JwtStrategy, passport_1.PassportModule, auth_rate_limiter_service_1.AuthRateLimiterService, sms_gateway_service_1.SmsGatewayService],
    })
], AuthModule);
//# sourceMappingURL=auth.module.js.map