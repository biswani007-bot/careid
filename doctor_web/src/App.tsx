import React from 'react';
import { AppRouter } from '@/routes';
import { AuthProvider } from '@/context/AuthContext';
import { ClinicalSubjectProvider } from '@/context/ClinicalSubjectContext';

export const App: React.FC = () => {
  return (
    <AuthProvider>
      <ClinicalSubjectProvider>
        <AppRouter />
      </ClinicalSubjectProvider>
    </AuthProvider>
  );
};

export default App;
