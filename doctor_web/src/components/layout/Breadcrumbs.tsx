import React from 'react';
import { Link, useLocation } from 'react-router-dom';
import { ChevronRight } from 'lucide-react';
import { useClinicalSubject } from '@/context/ClinicalSubjectContext';
import { appendSubjectQueryParams, resolveProfileRoute, resolveSubjectFromSearchParams } from '@/utils/clinicalSubject';

export interface BreadcrumbItem {
  label: string;
  href?: string;
}

interface BreadcrumbsProps {
  items?: BreadcrumbItem[];
}

// Route path to readable name map (aligned with Figma node 1:473)
const ROUTE_LABEL_MAP: Record<string, string> = {
  dashboard: 'Dashboard',
  patients: 'Patient Details',
  new: 'Register Patient',
  records: 'Health Records',
  labs: 'Lab Results',
  ocr: 'OCR Verification',
  upload: 'Upload Document',
  referrals: 'Referrals',
  reports: 'Clinical Reports',
  'treatment-offers': 'Treatment Lifecycle',
  'clinical-subjects': 'Patients',
  family: 'Family Member',
  settings: 'Settings',
  notifications: 'Notification Center',
  veterinary: 'Veterinary Workspace',
  pets: 'Companion Animals',
  owners: 'Pet Owners',
};

export const Breadcrumbs: React.FC<BreadcrumbsProps> = ({ items }) => {
  const location = useLocation();
  const { selectedSubject } = useClinicalSubject();

  // Derive breadcrumbs from path if items not provided
  const derivedItems: BreadcrumbItem[] = React.useMemo(() => {
    if (items && items.length > 0) return items;

    const searchParams = new URLSearchParams(location.search);
    const resolvedSubject = resolveSubjectFromSearchParams(searchParams, undefined, selectedSubject);
    const dynamicProfileHref =
      resolvedSubject.patientProfileId || resolvedSubject.familyMemberId
        ? resolveProfileRoute(resolvedSubject.patientProfileId, resolvedSubject.familyMemberId)
        : undefined;

    // Direct Figma frame breadcrumb alignments
    if (location.pathname === '/records') {
      const trail: BreadcrumbItem[] = [
        { label: 'Dashboard', href: '/dashboard' },
        { label: 'Patients', href: '/patients' },
      ];
      if (dynamicProfileHref) {
        trail.push({
          label: resolvedSubject.isFamilyMember ? 'Family Member Profile' : 'Patient Profile',
          href: dynamicProfileHref,
        });
      }
      trail.push({ label: 'Medical Records' });
      return trail;
    }
    if (location.pathname === '/records/labs' || location.pathname.startsWith('/records/labs/')) {
      return [
        { label: 'Reports', href: '/reports' },
        { label: 'Laboratory Report' },
      ];
    }
    if (location.pathname === '/records/imaging' || location.pathname.startsWith('/records/imaging/')) {
      return [
        { label: 'Reports', href: '/reports' },
        { label: 'Imaging' },
      ];
    }
    if (location.pathname === '/patients/new') {
      return [
        { label: 'Dashboard', href: '/dashboard' },
        { label: 'Patients', href: '/patients' },
        { label: 'New Patient' },
      ];
    }
    if (location.pathname === '/records/prescriptions/new') {
      return [
        { label: 'Dashboard', href: '/dashboard' },
        { label: 'Patients', href: '/patients' },
        {
          label: 'Prescriptions',
          href: appendSubjectQueryParams('/records/prescriptions', {
            patientId: resolvedSubject.bookingAccountId || resolvedSubject.patientProfileId || undefined,
            bookingAccountId: resolvedSubject.bookingAccountId || undefined,
            familyMemberId: resolvedSubject.familyMemberId || undefined,
            recipientType: resolvedSubject.clinicalSubjectType,
          }),
        },
        { label: 'New Prescription' },
      ];
    }
    if (
      location.pathname === '/cash-discount-requests' ||
      location.pathname.startsWith('/cash-discount-requests/')
    ) {
      return [
        { label: 'Dashboard', href: '/dashboard' },
        { label: 'Cash Discount Requests' },
      ];
    }
    if (location.pathname === '/records/prescriptions') {
      // Figma frame 1:6396 uses the dedicated Patient Medical Record banner instead of breadcrumbs
      return [];
    }
    if (location.pathname.startsWith('/records/') && !location.pathname.startsWith('/records/prescriptions')) {
      // Document viewer frame 1:5719 uses clean toolbar without top breadcrumb
      return [];
    }
    if (
      location.pathname.includes('/financing') ||
      location.pathname.includes('/cath-lab-safety') ||
      location.pathname.includes('/encounter') ||
      location.pathname.includes('/post-op') ||
      location.pathname.includes('/completed') ||
      location.pathname.includes('/pre-op') ||
      location.pathname.includes('/ocr') ||
      location.pathname.includes('/records/upload') ||
      location.pathname.includes('/records/ocr') ||
      location.pathname.includes('/accepted') ||
      location.pathname.includes('/clearance') ||
      location.pathname.includes('/schedule') ||
      location.pathname.includes('/appointment') ||
      location.pathname.includes('/check-in') ||
      location.pathname.includes('/day-of-checkin') ||
      location.pathname.includes('/scheduled') ||
      (location.pathname.startsWith('/referrals/') && location.pathname !== '/referrals') ||
      location.pathname.startsWith('/reports/critical') ||
      location.pathname.startsWith('/settings') ||
      location.pathname === '/notifications' ||
      location.pathname === '/support'
    ) {
      // Frames render their own integrated patient-contextual header breadcrumbs
      return [];
    }
    if (location.pathname === '/referrals') {
      return [
        { label: 'Home', href: '/dashboard' },
        { label: 'Referrals' },
      ];
    }
    if (location.pathname === '/reports') {
      return [
        { label: 'Dashboard', href: '/dashboard' },
        { label: 'Reports' },
      ];
    }
    const urlPatientId = searchParams.get('patientId')?.trim();
    const urlFamilyMemberId = searchParams.get('familyMemberId')?.trim();
    const navState = location.state as { patientName?: string; patientCid?: string; patientId?: string } | undefined;
    const isNavStateMatchingUrl =
      !urlPatientId || (navState?.patientId && navState.patientId.toLowerCase() === urlPatientId.toLowerCase());
    const patientLabel =
      isNavStateMatchingUrl && navState?.patientName
        ? `${navState.patientName}${navState.patientCid ? ` (${navState.patientCid})` : ''}`
        : selectedSubject?.displayName || 'Patient Context';
    const patientHref = urlPatientId || urlFamilyMemberId
      ? resolveProfileRoute(urlPatientId, urlFamilyMemberId)
      : navState?.patientId
        ? resolveProfileRoute(navState.patientId, urlFamilyMemberId)
        : dynamicProfileHref || '/treatment-offers';

    if (location.pathname.startsWith('/treatment-offers/new')) {
      return [
        { label: 'Consultations & Offers', href: '/treatment-offers' },
        { label: patientLabel, href: patientHref },
        { label: 'Create Treatment Offer' },
      ];
    }
    if (location.pathname.includes('/review')) {
      return [
        { label: 'Consultations & Offers', href: '/treatment-offers' },
        { label: patientLabel, href: patientHref },
        { label: 'Create Treatment Offer', href: '/treatment-offers/new/step-1' },
        { label: 'Review & Send Offer' },
      ];
    }
    if (location.pathname.includes('/sent') || location.pathname.includes('/status')) {
      return [
        { label: 'Consultations & Offers', href: '/treatment-offers' },
        { label: patientLabel, href: patientHref },
        { label: 'Treatment Offer' },
      ];
    }

    // Suppress breadcrumb trail on veterinary dashboard root
    if (location.pathname === '/veterinary' || location.pathname === '/veterinary/dashboard') {
      return [];
    }

    const isVeterinaryRoute =
      location.pathname.startsWith('/veterinary') || location.pathname.startsWith('/pets');

    const pathSegments = location.pathname.split('/').filter(Boolean);
    if (pathSegments.length === 0 || (pathSegments.length === 1 && pathSegments[0] === 'dashboard')) {
      return [{ label: 'Dashboard' }];
    }

    const trail: BreadcrumbItem[] = isVeterinaryRoute
      ? [{ label: 'Dashboard', href: '/veterinary/dashboard' }]
      : [{ label: 'Dashboard', href: '/dashboard' }];

    // For veterinary routes, skip the top-level 'veterinary' segment since root already points to /veterinary/dashboard
    const effectiveSegments =
      isVeterinaryRoute && pathSegments[0] === 'veterinary'
        ? pathSegments.slice(1)
        : pathSegments;

    let accumulatedPath =
      isVeterinaryRoute && pathSegments[0] === 'veterinary' ? '/veterinary' : '';

    effectiveSegments.forEach((segment, index) => {
      accumulatedPath += `/${segment}`;
      const isLast = index === effectiveSegments.length - 1;
      const isFamilyProfileSegment =
        index === 2 &&
        effectiveSegments[0] === 'clinical-subjects' &&
        effectiveSegments[1] === 'family';
      if (index === 1 && effectiveSegments[0] === 'clinical-subjects' && segment === 'family') {
        return;
      }
      const label =
        index === 1 && effectiveSegments[0] === 'patients'
          ? 'Patient Profile'
          : isFamilyProfileSegment
            ? 'Family Member Profile'
            : ROUTE_LABEL_MAP[segment] || segment.charAt(0).toUpperCase() + segment.slice(1);

      trail.push({
        label,
        href: isLast ? undefined : accumulatedPath,
      });
    });

    return trail;
  }, [items, location.pathname, location.search, location.state, selectedSubject]);

  if (
    derivedItems.length === 0 ||
    (derivedItems.length <= 1 && derivedItems[0]?.label === 'Dashboard') ||
    location.pathname === '/patients'
  ) {
    return null; // Keep top clean as in Figma nodes 1:154 and 1:6657
  }

  return (
    <nav aria-label="Breadcrumb" className="mb-4 text-base font-normal text-[#494552] print:hidden no-print">
      <ol className="flex items-center gap-2 flex-wrap">
        {derivedItems.map((item, index) => {
          const isLast = index === derivedItems.length - 1;

          return (
            <li key={`${item.label}-${index}`} className="flex items-center gap-2">
              {index > 0 && (
                <ChevronRight className="size-4 text-[#494552] shrink-0" aria-hidden="true" />
              )}
              {item.href && !isLast ? (
                <Link
                  to={item.href}
                  className="hover:text-[#191c1d] transition-colors focus:outline-none focus:ring-1 focus:ring-[#5b14b8] rounded px-1 -mx-1"
                >
                  {item.label}
                </Link>
              ) : (
                <span
                  className={isLast ? 'text-[#191c1d] font-medium' : 'text-[#494552]'}
                  aria-current={isLast ? 'page' : undefined}
                >
                  {item.label}
                </span>
              )}
            </li>
          );
        })}
      </ol>
    </nav>
  );
};
