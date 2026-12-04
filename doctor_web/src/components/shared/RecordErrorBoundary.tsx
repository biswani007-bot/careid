import React, { Component, ErrorInfo, ReactNode } from 'react';
import { useNavigate, useRouteError } from 'react-router-dom';
import { AlertTriangle, RotateCw, ArrowLeft } from 'lucide-react';

interface Props {
  children: ReactNode;
}

interface State {
  hasError: boolean;
  error: Error | null;
}

/**
 * React Error Boundary component to catch rendering errors in Health Record detail views.
 * Prevents full application crashes (e.g. React Error #310 or render exceptions)
 * and displays an accessible clinical recovery interface without raw stack traces.
 */
export class RecordErrorBoundary extends Component<Props, State> {
  public state: State = {
    hasError: false,
    error: null,
  };

  public static getDerivedStateFromError(error: Error): State {
    return { hasError: true, error };
  }

  public componentDidCatch(error: Error, errorInfo: ErrorInfo) {
    console.error('[RecordErrorBoundary] Caught rendering exception:', error, errorInfo);
  }

  public render() {
    if (this.state.hasError) {
      return (
        <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
          <div className="size-16 rounded-full bg-rose-50 text-[#ba1a1a] mx-auto flex items-center justify-center">
            <AlertTriangle className="size-8" />
          </div>
          <h2 className="text-xl font-bold text-slate-900">
            Unable to load this health record
          </h2>
          <div className="p-3 bg-rose-50/70 border border-rose-200 rounded-xl text-xs text-rose-800 max-w-md mx-auto leading-relaxed">
            An unexpected error occurred while rendering this health record. The clinical data remains safe.
          </div>
          <div className="flex items-center justify-center gap-3 pt-2">
            <button
              type="button"
              onClick={() => window.location.reload()}
              className="px-4 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
            >
              <RotateCw className="size-3.5" />
              <span>Retry</span>
            </button>
            <button
              type="button"
              onClick={() => {
                window.location.href = '/records';
              }}
              className="px-4 py-2.5 rounded-xl bg-white border border-[#cbc4d4] text-[#191c1d] text-xs font-semibold hover:bg-slate-50 transition-colors inline-flex items-center gap-1.5 cursor-pointer"
            >
              <ArrowLeft className="size-3.5" />
              <span>Back to Health Records</span>
            </button>
          </div>
        </div>
      );
    }

    return this.props.children;
  }
}

/**
 * Route-level Error Element for React Router Data API.
 */
export const RecordRouteErrorElement: React.FC = () => {
  const navigate = useNavigate();
  const error = useRouteError();

  console.error('[RecordRouteErrorElement] Route error:', error);

  return (
    <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
      <div className="size-16 rounded-full bg-rose-50 text-[#ba1a1a] mx-auto flex items-center justify-center">
        <AlertTriangle className="size-8" />
      </div>
      <h2 className="text-xl font-bold text-slate-900">
        Unable to load this health record
      </h2>
      <div className="p-3 bg-rose-50/70 border border-rose-200 rounded-xl text-xs text-rose-800 max-w-md mx-auto leading-relaxed">
        An unexpected error occurred while loading this health record route.
      </div>
      <div className="flex items-center justify-center gap-3 pt-2">
        <button
          type="button"
          onClick={() => window.location.reload()}
          className="px-4 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
        >
          <RotateCw className="size-3.5" />
          <span>Retry</span>
        </button>
        <button
          type="button"
          onClick={() => navigate('/records')}
          className="px-4 py-2.5 rounded-xl bg-white border border-[#cbc4d4] text-[#191c1d] text-xs font-semibold hover:bg-slate-50 transition-colors inline-flex items-center gap-1.5 cursor-pointer"
        >
          <ArrowLeft className="size-3.5" />
          <span>Back to Health Records</span>
        </button>
      </div>
    </div>
  );
};
