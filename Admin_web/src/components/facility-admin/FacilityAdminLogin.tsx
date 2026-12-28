import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { Mail, KeyRound, ShieldCheck, Loader2, ArrowLeft } from 'lucide-react';
import careidFullLogo from '../../assets/dashboard/careid-full-logo-transparent.png';
import {
  facilityAdminAuthApi,
  saveFacilityAdminSession,
} from '../../services/facilityAdminService';

export const FacilityAdminLogin: React.FC = () => {
  const navigate = useNavigate();
  const [step, setStep] = useState<'email' | 'otp'>('email');
  const [email, setEmail] = useState('');
  const [otp, setOtp] = useState('');
  const [challengeId, setChallengeId] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [info, setInfo] = useState('');
  const [cooldown, setCooldown] = useState(0);

  useEffect(() => {
    if (cooldown <= 0) return;
    const t = setTimeout(() => setCooldown((c) => c - 1), 1000);
    return () => clearTimeout(t);
  }, [cooldown]);

  const handleRequestOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');
    setInfo('');
    if (!email.trim() || !email.includes('@')) {
      setError('Please enter your registered Facility Admin Login Email.');
      return;
    }
    setLoading(true);
    try {
      const res = await facilityAdminAuthApi.requestEmailOtp(email);
      const data: any = res.data || res;
      setChallengeId(data.challengeId);
      setStep('otp');
      setCooldown(30);
      setInfo(data.message || 'If eligible, a 6-digit verification code has been sent to your email.');
    } catch (err: any) {
      setError(err?.message || 'Unable to send OTP. Please try again.');
    } finally {
      setLoading(false);
    }
  };

  const handleVerifyOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');
    if (!/^\d{6}$/.test(otp.trim())) {
      setError('Please enter the 6-digit numeric verification code.');
      return;
    }
    setLoading(true);
    try {
      const res = await facilityAdminAuthApi.verifyEmailOtp(challengeId, email, otp.trim());
      const data: any = res.data || res;
      if (!data?.accessToken) {
        throw new Error('Authentication failed: no session token returned.');
      }
      saveFacilityAdminSession({
        accessToken: data.accessToken,
        refreshToken: data.refreshToken,
        user: {
          id: data.user?.id || '',
          email: email.trim().toLowerCase(),
          roles: data.user?.roles || ['FACILITY_ADMIN'],
        },
      });
      navigate('/facility-admin/dashboard', { replace: true });
    } catch (err: any) {
      setError(err?.message || 'Invalid or expired OTP code.');
    } finally {
      setLoading(false);
    }
  };

  const handleResend = async () => {
    if (cooldown > 0 || !challengeId) return;
    setError('');
    setLoading(true);
    try {
      const res = await facilityAdminAuthApi.resendEmailOtp(challengeId, email);
      const data: any = res.data || res;
      if (data?.challengeId) setChallengeId(data.challengeId);
      setCooldown(30);
      setInfo('A new verification code has been sent.');
    } catch (err: any) {
      setError(err?.message || 'Unable to resend OTP.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-gradient-to-br from-[#faf8ff] via-white to-[#f3efff] flex items-center justify-center p-4">
      <div className="w-full max-w-md bg-white rounded-2xl border border-[#e8e4ef] shadow-lg p-8">
        <div className="flex flex-col items-center text-center mb-6">
          <img src={careidFullLogo} alt="CareID" className="h-14 w-auto mb-3 object-contain" />
          <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-[#f3efff] text-[#5b14b8] text-xs font-semibold">
            <ShieldCheck size={14} /> Facility Admin Portal
          </span>
          <h1 className="text-xl font-bold text-[#191c1d] mt-3">
            {step === 'email' ? 'Sign in with Email OTP' : 'Verify 6-digit Code'}
          </h1>
          <p className="text-xs text-[#494552] mt-1">
            {step === 'email'
              ? 'Enter the Facility Admin Login Email assigned to your facility.'
              : `Enter the verification code sent to ${email}`}
          </p>
        </div>

        {error && (
          <div className="mb-4 p-3 rounded-xl bg-red-50 border border-red-200 text-xs text-red-700">
            {error}
          </div>
        )}
        {info && (
          <div className="mb-4 p-3 rounded-xl bg-[#f3efff] border border-[#ddd2f5] text-xs text-[#28006d]">
            {info}
          </div>
        )}

        {step === 'email' ? (
          <form onSubmit={handleRequestOtp} className="space-y-4">
            <div>
              <label className="block text-xs font-semibold text-[#494552] mb-1.5">
                Facility Admin Login Email
              </label>
              <div className="relative">
                <Mail size={16} className="absolute left-3.5 top-1/2 -translate-y-1/2 text-[#7a7583]" />
                <input
                  type="email"
                  required
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  placeholder="admin@yourfacility.org"
                  className="w-full pl-10 pr-4 py-2.5 rounded-xl border border-[#cbc4d4] text-sm focus:outline-none focus:border-[#5b14b8]"
                />
              </div>
            </div>
            <button
              type="submit"
              disabled={loading}
              className="w-full py-2.5 rounded-xl bg-[#5b14b8] hover:bg-[#491096] text-white text-sm font-semibold flex items-center justify-center gap-2 disabled:opacity-60"
            >
              {loading && <Loader2 size={16} className="animate-spin" />}
              Send Verification Code
            </button>
          </form>
        ) : (
          <form onSubmit={handleVerifyOtp} className="space-y-4">
            <div>
              <label className="block text-xs font-semibold text-[#494552] mb-1.5">
                Verification Code (OTP)
              </label>
              <div className="relative">
                <KeyRound size={16} className="absolute left-3.5 top-1/2 -translate-y-1/2 text-[#7a7583]" />
                <input
                  type="text"
                  inputMode="numeric"
                  maxLength={6}
                  required
                  value={otp}
                  onChange={(e) => setOtp(e.target.value.replace(/\D/g, '').slice(0, 6))}
                  placeholder="123456"
                  className="w-full pl-10 pr-4 py-2.5 rounded-xl border border-[#cbc4d4] text-sm tracking-widest font-mono focus:outline-none focus:border-[#5b14b8]"
                />
              </div>
            </div>
            <button
              type="submit"
              disabled={loading}
              className="w-full py-2.5 rounded-xl bg-[#5b14b8] hover:bg-[#491096] text-white text-sm font-semibold flex items-center justify-center gap-2 disabled:opacity-60"
            >
              {loading && <Loader2 size={16} className="animate-spin" />}
              Verify & Sign In
            </button>
            <div className="flex items-center justify-between text-xs pt-1">
              <button
                type="button"
                onClick={() => {
                  setStep('email');
                  setOtp('');
                  setError('');
                }}
                className="text-[#494552] hover:text-[#28006d] inline-flex items-center gap-1"
              >
                <ArrowLeft size={13} /> Change Email
              </button>
              <button
                type="button"
                onClick={handleResend}
                disabled={cooldown > 0 || loading}
                className="text-[#5b14b8] font-semibold disabled:text-[#9c96a6]"
              >
                {cooldown > 0 ? `Resend in ${cooldown}s` : 'Resend OTP'}
              </button>
            </div>
          </form>
        )}

        <div className="mt-6 pt-4 border-t border-[#f0ecf7] text-center">
          <button
            type="button"
            onClick={() => navigate('/')}
            className="text-xs text-[#7a7583] hover:text-[#5b14b8]"
          >
            Super Admin Login
          </button>
        </div>
      </div>
    </div>
  );
};

export default FacilityAdminLogin;
