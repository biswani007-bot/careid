import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { execFileSync } from 'node:child_process';

export const RUN_ID = `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 6)}`;

export function tagTitle(label: string): string {
  return `[E2E-TEST-${RUN_ID}] ${label}`;
}

export const KNOWN_ACTORS = {
  patients: {
    biswaswagat: {
      userId: '3d464d55-f530-44c8-b150-fce61fc7dc46',
      patientProfileId: 'fe398232-7c19-49af-adc0-ec26d71d8aec',
      phone: '+919348574792',
      fullName: 'biswaswagat',
    },
    biswaPatient: {
      userId: '88e35929-d3e0-41a4-856a-c9696bf22dea',
      patientProfileId: '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4',
      phone: '+16505550004',
      fullName: 'Biswa Patient',
    },
    isoAlpha: {
      userId: '00000000-0000-0000-0000-000000000771',
      patientProfileId: '11111111-0000-0000-0000-000000000771',
      phone: '+16505557771',
      fullName: 'AlphaUser IsolationOne',
    },
    isoBeta: {
      userId: '00000000-0000-0000-0000-000000000772',
      patientProfileId: '22222222-0000-0000-0000-000000000772',
      phone: '+16505557772',
      fullName: 'BetaUser IsolationTwo',
    },
  },
  familyMembers: {
    testing: {
      id: 'dbe2671d-4966-42c7-8e41-80c86f305dcc',
      patientProfileId: 'fe398232-7c19-49af-adc0-ec26d71d8aec',
      fullName: 'testing',
      relationship: 'Sibling',
      status: 'ACTIVE',
    },
    yhhvg: {
      id: 'a09ed3bb-90f5-4e1f-bfad-85da7532149b',
      patientProfileId: 'fe398232-7c19-49af-adc0-ec26d71d8aec',
      fullName: 'yhhvg',
      relationship: 'Child / Minor',
      status: 'ACTIVE',
    },
    sophiaArchived: {
      id: 'c4fe76b6-3506-4823-8dbb-159385b27e61',
      patientProfileId: 'fe398232-7c19-49af-adc0-ec26d71d8aec',
      fullName: 'Sophia Davis',
      relationship: 'Sister',
      status: 'ARCHIVED',
    },
    aaravPatient: {
      id: '71a4dc50-b260-4eda-9312-f016962d5f74',
      patientProfileId: '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4',
      fullName: 'Aarav Patient',
      relationship: 'SON',
      status: 'ACTIVE',
    },
  },
  doctors: {
    drSarah: {
      doctorProfileId: '771bee09-3092-4599-9e76-fc31f97f7d05',
      userId: '5cb9e3a5-6dab-4757-9143-524e317c1aaa',
      phone: '+16505550003',
      fullName: 'Dr. Sarah Jenkins, MD',
      practiceType: 'HUMAN_HEALTHCARE',
    },
    drSwagat: {
      doctorProfileId: '4e417b7a-448c-4993-88dc-2b8f96996a12',
      userId: '4c8b1b33-cd39-43d7-87da-3ce459f220b4',
      phone: '+919692625703',
      fullName: 'Dr. swagat prakash',
      practiceType: 'HUMAN_HEALTHCARE',
    },
    drJohn: {
      doctorProfileId: '058e3aa8-c9bc-467a-ba11-9946938246a3',
      userId: 'e392e66d-7e5a-43a8-9c38-a4ab39c8dbfa',
      phone: '+16505553388',
      fullName: 'Dr. John Smith, MD',
      practiceType: 'HUMAN_HEALTHCARE',
    },
    drEmilyVet: {
      doctorProfileId: 'ef13c89d-abd8-4d71-9042-b3b609267d9d',
      userId: '12fcede7-9f0c-45d3-bd30-26b9104df134',
      phone: '+16505555120',
      fullName: 'Dr. Emily Thorne, DVM',
      practiceType: 'VETERINARY_MEDICINE',
    },
  },
} as const;

export const HISTORICAL_BISWASWAGAT_PRESCRIPTION_IDS = [
  '4c56ce96-fc6e-4e14-b309-2d93c019eec1',
  '24c51f08-7879-4978-8fe3-d46b9ce5543c',
  '9d8f33f2-3c56-4574-bf95-5fbcc70104f1',
] as const;

export const LEGACY_2026_12_03_REPORT_IDS = [
  '9055a2d5-c949-4e97-a052-8bf00c30cc50',
  '9d5b9843-de50-4078-8e1b-97a9d58a3123',
  'd95912d5-9b49-4f24-955d-8dbc4505ae11',
  'd567ca47-4941-4072-9c68-a3716fbb2d3d',
  '51462069-4f8d-44e2-aa8d-0652e901d746',
  'c40a28eb-2ead-47be-88d0-13b8ec975f2c',
] as const;

export const EXISTING_APPOINTMENT_IDS = [
  'c82f5d22-dd66-41e9-8bbe-80660542c108',
  'ff16fef3-a3c4-4d45-b858-b0d26ec8a5bb',
  '6119c613-ed86-43b4-bb36-acf3629a88dc',
] as const;

export const PROTECTED_PREEXISTING_IDS = new Set<string>([
  KNOWN_ACTORS.patients.biswaswagat.patientProfileId,
  KNOWN_ACTORS.patients.biswaPatient.patientProfileId,
  KNOWN_ACTORS.familyMembers.testing.id,
  KNOWN_ACTORS.familyMembers.yhhvg.id,
  KNOWN_ACTORS.familyMembers.sophiaArchived.id,
  KNOWN_ACTORS.familyMembers.aaravPatient.id,
  ...HISTORICAL_BISWASWAGAT_PRESCRIPTION_IDS,
  ...LEGACY_2026_12_03_REPORT_IDS,
  ...EXISTING_APPOINTMENT_IDS,
]);

// Valid 1x1 transparent PNG binary
export function buildMinimalPngBytes(): Uint8Array {
  return Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
    'base64',
  );
}

// Valid minimal PDF binary
export function buildMinimalPdfBytes(label = 'CareID E2E Document'): Uint8Array {
  const safe = label.replace(/[()\\]/g, ' ');
  const stream = `BT /F1 12 Tf 72 720 Td (${safe}) Tj ET`;
  const pdf =
    `%PDF-1.4\n` +
    `1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n` +
    `2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n` +
    `3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >> endobj\n` +
    `4 0 obj << /Length ${stream.length} >> stream\n${stream}\nendstream endobj\n` +
    `xref\n0 5\n0000000000 65535 f \n` +
    `trailer << /Size 5 /Root 1 0 R >>\nstartxref\n0\n%%EOF\n`;
  return Buffer.from(pdf, 'utf8');
}

export function buildCorruptedBytes(): Uint8Array {
  return Buffer.from('NOT_A_VALID_PNG_OR_PDF_PAYLOAD_0xDEADBEEF', 'utf8');
}

export function futureDateStr(daysAhead = 30): string {
  const d = new Date(Date.now() + daysAhead * 24 * 60 * 60 * 1000);
  return d.toISOString().slice(0, 10);
}

export function uniqueTimeSlot(seq: number): string {
  const slotIdx = seq % 72; // 08:00 .. 19:50 in 10-min increments
  const totalMinutes = 8 * 60 + slotIdx * 10;
  const hh = String(Math.floor(totalMinutes / 60)).padStart(2, '0');
  const mm = String(totalMinutes % 60).padStart(2, '0');
  return `${hh}:${mm}`;
}

export interface DecodedJwt {
  header: Record<string, unknown>;
  payload: Record<string, unknown>;
  signature: string;
}

export function decodeJwt(token: string): DecodedJwt {
  const parts = token.split('.');
  if (parts.length !== 3) {
    throw new Error(`Invalid JWT structure: expected 3 parts, got ${parts.length}`);
  }
  const header = JSON.parse(Buffer.from(parts[0], 'base64url').toString('utf8')) as Record<string, unknown>;
  const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8')) as Record<string, unknown>;
  return { header, payload, signature: parts[2] };
}

const SECRET_PATTERNS: Array<{ name: string; regex: RegExp }> = [
  { name: 'PEM_PRIVATE_KEY', regex: /-----BEGIN [A-Z ]*PRIVATE KEY-----/ },
  { name: 'JSON_PRIVATE_KEY', regex: /"private_key"\s*:\s*"/ },
  { name: 'JSON_PRIVATE_KEY_ID', regex: /"private_key_id"\s*:\s*"/ },
  { name: 'GSA_CLIENT_EMAIL_JSON', regex: /"client_email"\s*:\s*"[^"]*@[^"]*\.iam\.gserviceaccount\.com"/ },
  { name: 'GSA_DOMAIN', regex: /\.iam\.gserviceaccount\.com/ },
];

export function scanTextForSecrets(text: string, sourceLabel: string): string[] {
  const hits: string[] = [];
  for (const pat of SECRET_PATTERNS) {
    if (pat.regex.test(text)) {
      hits.push(`${pat.name} in ${sourceLabel}`);
    }
  }
  return hits;
}

export function scanPathForSecrets(targetPath: string): string[] {
  // Safety guard: NEVER read backend/secrets or any .json under secrets/
  const normalized = path.resolve(targetPath).toLowerCase();
  if (normalized.includes(`${path.sep}secrets${path.sep}`) || normalized.endsWith(`${path.sep}secrets`)) {
    throw new Error(`SAFETY ABORT: Refusing to scan secrets directory: ${targetPath}`);
  }
  if (!fs.existsSync(targetPath)) {
    return [];
  }

  const hits: string[] = [];
  const stack = [targetPath];
  const textExts = new Set(['.ts', '.tsx', '.js', '.mjs', '.cjs', '.json', '.yaml', '.yml', '.dart', '.html', '.css', '.env', '.txt', '.md']);

  while (stack.length > 0) {
    const current = stack.pop()!;
    const stat = fs.statSync(current);
    if (stat.isDirectory()) {
      const base = path.basename(current).toLowerCase();
      if (base === 'node_modules' || base === '.git' || base === 'secrets' || base === 'build') {
        continue;
      }
      for (const entry of fs.readdirSync(current)) {
        stack.push(path.join(current, entry));
      }
    } else if (stat.isFile()) {
      const ext = path.extname(current).toLowerCase();
      if (!textExts.has(ext) && stat.size > 2 * 1024 * 1024) continue;
      if (stat.size > 10 * 1024 * 1024) continue;
      try {
        const content = fs.readFileSync(current, 'utf8');
        hits.push(...scanTextForSecrets(content, current));
      } catch {
        // Ignore unreadable binary asset
      }
    }
  }
  return hits;
}

export function listDoctorWebAssetUrls(distAssetsDir = 'D:\\careid\\doctor_web\\dist\\assets'): string[] {
  if (!fs.existsSync(distAssetsDir)) {
    return [];
  }
  return fs
    .readdirSync(distAssetsDir)
    .filter((f) => /\.(js|mjs|css)$/i.test(f))
    .map((f) => `/assets/${f}`);
}

export async function scanLiveDoctorWebAndFrontends(
  doctorWebUrl: string,
  fetchRaw: (url: string) => Promise<{ status: number; text: string }>,
): Promise<string[]> {
  const hits: string[] = [];

  // 1. Live Doctor Web HTML + referenced assets + any lazy-loaded JS/CSS chunks referenced inside live bundles
  const webRoot = await fetchRaw(doctorWebUrl);
  if (webRoot.status !== 200) {
    throw new Error(`Doctor Web root ${doctorWebUrl} returned HTTP ${webRoot.status} (expected 200)`);
  }
  hits.push(...scanTextForSecrets(webRoot.text, doctorWebUrl));

  const visited = new Set<string>();
  const queue: string[] = [];
  const enqueueFromText = (text: string) => {
    for (const m of text.matchAll(/(?:src=|href=|["'`])(\/?assets\/[A-Za-z0-9_.-]+\.(?:js|mjs|css))["'`]?/g)) {
      const assetPath = m[1].startsWith('/') ? m[1] : `/${m[1]}`;
      if (!visited.has(assetPath)) {
        visited.add(assetPath);
        queue.push(assetPath);
      }
    }
  };
  enqueueFromText(webRoot.text);

  while (queue.length > 0) {
    const assetPath = queue.shift()!;
    const fullUrl = `${doctorWebUrl}${assetPath}`;
    const asset = await fetchRaw(fullUrl);
    if (asset.status !== 200) {
      throw new Error(`Doctor Web asset ${assetPath} returned HTTP ${asset.status} (expected 200)`);
    }
    hits.push(...scanTextForSecrets(asset.text, fullUrl));
    if (assetPath.endsWith('.js') || assetPath.endsWith('.mjs')) {
      enqueueFromText(asset.text);
    }
  }

  // 2. Local frontend workspaces & all dist/assets files on disk (never touching backend/secrets)
  for (const p of [
    'D:\\careid\\doctor_web\\dist',
    'D:\\careid\\doctor_web\\src',
    'D:\\careid\\CAREID_patient_app\\lib',
    'D:\\careid\\CAREID_patient_app\\assets',
    'D:\\careid\\CAREID_patient_app\\pubspec.yaml',
    'D:\\careid\\CAREID_doctor_app\\lib',
    'D:\\careid\\CAREID_doctor_app\\assets',
    'D:\\careid\\CAREID_doctor_app\\pubspec.yaml',
  ]) {
    hits.push(...scanPathForSecrets(p));
  }

  // 3. Built Flutter APK ZIP entries & bundled asset manifests (without reading backend/secrets)
  for (const apk of [
    'D:\\careid\\CAREID_patient_app\\build\\app\\outputs\\flutter-apk\\app-debug.apk',
    'D:\\careid\\CAREID_doctor_app\\build\\app\\outputs\\flutter-apk\\app-debug.apk',
  ]) {
    hits.push(...scanApkZipForSecrets(apk));
  }

  return hits;
}

export function scanApkZipForSecrets(apkPath: string): string[] {
  if (!fs.existsSync(apkPath)) {
    return [];
  }
  const hits: string[] = [];
  const fd = fs.openSync(apkPath, 'r');
  try {
    const stat = fs.fstatSync(fd);
    const tailLen = Math.min(stat.size, 65557);
    const tailBuf = Buffer.alloc(tailLen);
    fs.readSync(fd, tailBuf, 0, tailLen, stat.size - tailLen);

    let eocdOffset = -1;
    for (let i = tailLen - 22; i >= 0; i--) {
      if (tailBuf.readUInt32LE(i) === 0x06054b50) {
        eocdOffset = i;
        break;
      }
    }
    if (eocdOffset === -1) {
      return [];
    }

    const cdSize = tailBuf.readUInt32LE(eocdOffset + 12);
    const cdOffset = tailBuf.readUInt32LE(eocdOffset + 16);
    const cdBuf = Buffer.alloc(cdSize);
    fs.readSync(fd, cdBuf, 0, cdSize, cdOffset);

    let pos = 0;
    const textAssetExts = new Set(['.json', '.yaml', '.yml', '.env', '.txt', '.properties']);
    while (pos + 46 <= cdBuf.length) {
      if (cdBuf.readUInt32LE(pos) !== 0x02014b50) break;
      const compressionMethod = cdBuf.readUInt16LE(pos + 10);
      const compSize = cdBuf.readUInt32LE(pos + 20);
      const uncompSize = cdBuf.readUInt32LE(pos + 24);
      const nameLen = cdBuf.readUInt16LE(pos + 28);
      const extraLen = cdBuf.readUInt16LE(pos + 30);
      const commentLen = cdBuf.readUInt16LE(pos + 32);
      const localHeaderOffset = cdBuf.readUInt32LE(pos + 42);

      const entryName = cdBuf.toString('utf8', pos + 46, pos + 46 + nameLen);
      const lowerName = entryName.toLowerCase();
      if (
        lowerName.includes('secrets/') ||
        lowerName.includes('careid-516522-') ||
        lowerName.includes('google-wallet-service') ||
        lowerName.includes('service-account')
      ) {
        hits.push(`SUSPICIOUS_APK_ENTRY in ${apkPath}!/${entryName}`);
      }

      const ext = path.extname(lowerName);
      if (
        lowerName.startsWith('assets/') &&
        textAssetExts.has(ext) &&
        uncompSize > 0 &&
        uncompSize <= 512 * 1024 &&
        compSize <= 512 * 1024 &&
        (compressionMethod === 0 || compressionMethod === 8)
      ) {
        const lh = Buffer.alloc(30);
        fs.readSync(fd, lh, 0, 30, localHeaderOffset);
        if (lh.readUInt32LE(0) === 0x04034b50) {
          const lhNameLen = lh.readUInt16LE(26);
          const lhExtraLen = lh.readUInt16LE(28);
          const dataOffset = localHeaderOffset + 30 + lhNameLen + lhExtraLen;
          const compBuf = Buffer.alloc(compSize);
          fs.readSync(fd, compBuf, 0, compSize, dataOffset);
          try {
            const raw = compressionMethod === 8 ? zlib.inflateRawSync(compBuf) : compBuf;
            hits.push(...scanTextForSecrets(raw.toString('utf8'), `${apkPath}!/${entryName}`));
          } catch {
            // Ignore non-UTF8 or corrupted entry
          }
        }
      }

      pos += 46 + nameLen + extraLen + commentLen;
    }
  } finally {
    fs.closeSync(fd);
  }
  return hits;
}

export function listGitTrackedSecretFiles(repoRoot = 'D:\\careid'): string[] {
  const out = execFileSync('git', ['ls-files'], { cwd: repoRoot, encoding: 'utf8' });
  const lines = out.split(/\r?\n/).filter(Boolean);
  return lines.filter((f) => {
    const lower = f.toLowerCase();
    return (
      lower.includes('secrets/') ||
      lower.includes('careid-516522-') ||
      lower.includes('google-wallet-service.json')
    );
  });
}
