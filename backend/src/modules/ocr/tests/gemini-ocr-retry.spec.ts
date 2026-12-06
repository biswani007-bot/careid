import { ConfigService } from '@nestjs/config';
import { GeminiOcrClient } from '../infrastructure/clients/gemini-ocr.client';

describe('Gemini OCR bounded retries', () => {
  let client: GeminiOcrClient;
  const success = () => new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: '{"title":"Synthetic document","confidence":0.8}' }] } }] }), { status: 200 });
  beforeEach(() => { client = new GeminiOcrClient(new ConfigService({ GEMINI_API_KEY: 'synthetic-test-key', GEMINI_MODEL: 'gemini-3.5-flash-lite' })); });
  afterEach(() => jest.restoreAllMocks());
  it('preserves multiple extracted medicines, quantity/refills and lab results without default confidence', async () => {
    const fields = { patientName: 'Synthetic Subject', medications: [{name:'Synthetic A', quantity:'2', refills:'0'}, {name:'Synthetic B', dose:'Written dose'}], laboratoryInvestigations: [{test:'Test A', value:'1', abnormalFlag:'H'}, {test:'Test B', value:'2'}] };
    jest.spyOn(global, 'fetch').mockResolvedValue(new Response(JSON.stringify({ candidates: [{content: {parts:[{text: JSON.stringify(fields)}]}}] }), {status:200}));
    await expect(client.extractHealthRecord(Buffer.from('synthetic'), 'application/pdf')).resolves.toMatchObject({...fields, confidence:0});
  });
  it('recovers from upstream 503 and preserves structured extraction', async () => {
    const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValueOnce(new Response('', { status: 503 })).mockResolvedValueOnce(success());
    const result = await client.extractHealthRecord(Buffer.from('synthetic'), 'image/png');
    expect(result.title).toBe('Synthetic document');
    expect(fetchMock).toHaveBeenCalledTimes(2);
    expect(String(fetchMock.mock.calls[0][0])).not.toContain('?key=');
  });
  it.each([400,401,403,404])('does not retry permanent upstream %i', async status => {
    const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValue(new Response('', { status }));
    await expect(client.extractHealthRecord(Buffer.from('synthetic'), 'application/pdf')).rejects.toThrow();
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });
  it('does not report malformed structured output as successful', async () => {
    jest.spyOn(global, 'fetch').mockResolvedValue(new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: 'not JSON' }] } }] }), { status: 200 }));
    await expect(client.extractHealthRecord(Buffer.from('synthetic'), 'image/png')).rejects.toThrow();
  });
  it('bounds repeated transient failures to three attempts', async () => {
    const mock = jest.spyOn(global, 'fetch').mockImplementation(async () => new Response('', { status: 503 }));
    await expect(client.extractInsuranceCard(Buffer.from('synthetic'), 'image/jpeg')).rejects.toThrow();
    expect(mock).toHaveBeenCalledTimes(3);
  });
  it('does not wait beyond total budget for a provider Retry-After', async () => {
    const mock = jest.spyOn(global, 'fetch').mockResolvedValue(new Response('', { status: 429, headers: { 'retry-after': '120' } }));
    await expect(client.extractHealthRecord(Buffer.from('synthetic'), 'application/pdf')).rejects.toThrow();
    expect(mock).toHaveBeenCalledTimes(1);
  });
  it('aborts a timed-out attempt and retries without overlapping requests', async () => {
    Object.assign(client, { timeoutMs: 10, totalTimeoutMs: 3000 });
    let aborted = false;
    const mock = jest.spyOn(global, 'fetch').mockImplementationOnce(async (_url, init) => {
      return new Promise<Response>((_resolve, reject) => init!.signal!.addEventListener('abort', () => {
        aborted = true; reject(new DOMException('Aborted', 'AbortError'));
      }, { once: true }));
    }).mockImplementationOnce(async () => { expect(aborted).toBe(true); return success(); });
    await expect(client.extractHealthRecord(Buffer.from('synthetic'), 'application/pdf')).resolves.toMatchObject({ title: 'Synthetic document' });
    expect(mock).toHaveBeenCalledTimes(2);
  });
  it('cancels the provider attempt at the overall deadline', async () => {
    Object.assign(client, { timeoutMs: 1000, totalTimeoutMs: 15 });
    const mock = jest.spyOn(global, 'fetch').mockImplementation(async (_url, init) => new Promise<Response>((_resolve, reject) => {
      init!.signal!.addEventListener('abort', () => reject(new DOMException('Aborted', 'AbortError')), { once: true });
    }));
    await expect(client.extractHealthRecord(Buffer.from('synthetic'), 'image/png')).rejects.toThrow();
    expect(mock).toHaveBeenCalledTimes(1);
  });
});
