import { BadRequestException, ForbiddenException, ValidationPipe } from '@nestjs/common';
import { ClinicalSubjectScopeService } from '@common/services/clinical-subject-scope.service';
import { CheckDrugInteractionRequestDto } from '../dto/prescription.dto';
import { DrugInteractionService } from '../drug-interaction.service';
import { PrescriptionRepository } from '../prescription.repository';
import { PrescriptionService } from '../prescription.service';

describe('RX-09 exact clinical subject screening', () => {
  const patient = '11111111-1111-4111-8111-111111111111';
  const A = '22222222-2222-4222-8222-222222222222';
  const B = '33333333-3333-4333-8333-333333333333';
  const foreign = '44444444-4444-4444-8444-444444444444';
  const appointment = '55555555-5555-4555-8555-555555555555';
  const encounter = '66666666-6666-4666-8666-666666666666';
  const proposed = [{drugName:'Amoxicillin'}, {drugName:'Cephalexin'}, {drugName:'Bactrim'}, {drugName:'Aspirin'}, {drugName:'Spironolactone'}, {drugName:'Omeprazole'}];
  let db: any, svc: PrescriptionService, scope: ClinicalSubjectScopeService, access: any;
  beforeEach(() => {
    db = {
      doctorProfile: { findUnique: jest.fn().mockResolvedValue({ id: 'doc-456' }) },
      patientProfile: {
        findFirst: jest.fn().mockResolvedValue({id: patient, userId:'patient-user'}),
        findUnique: jest.fn().mockResolvedValue({knownAllergies:['Penicillin']}),
      },
      familyMember: {findUnique: jest.fn(({where}) => Promise.resolve({id:where.id, patientProfileId:where.id===foreign?'other':patient, archivedAt:null,status:'ACTIVE'}))},
      clinicalDiagnosis: {findMany: jest.fn(({where}) => Promise.resolve(where.medicalRecord.familyMemberId===A?[{description:'Cephalosporin allergy'}]:where.medicalRecord.familyMemberId===B?[{description:'Sulfa allergy'}]:[]))},
      prescription: {findMany: jest.fn(({where}) => Promise.resolve([{appointmentId:appointment, encounterId:null, encounter:null, items:[{drugName:where.familyMemberId===A?'Lisinopril':where.familyMemberId===B?'Clopidogrel':'Warfarin'}]}]))},
      appointment: {findMany: jest.fn().mockResolvedValue([{id:appointment}]), findUnique: jest.fn().mockResolvedValue({id:appointment, doctorProfileId:'doc-456', patientProfileId:patient, familyMemberId:A, recipientType:'FAMILY_MEMBER',status:'IN_PROGRESS',isDeleted:false})},
      medicalEncounter: {findUnique: jest.fn().mockResolvedValue({appointmentId:appointment,doctorProfileId:'doc-456',medicalRecord:{patientProfileId:patient,familyMemberId:B,isDeleted:false}})},
    };
    scope = new ClinicalSubjectScopeService(db);
    jest.spyOn(scope,'verifySubjectConsentForClinician').mockResolvedValue(undefined);
    access={verifyAccess:jest.fn().mockResolvedValue(undefined)};
    svc=new PrescriptionService(new PrescriptionRepository(db),new DrugInteractionService(),undefined,access,scope);
  });
  const body=(member:string|null):CheckDrugInteractionRequestDto=>({patientProfileId:patient,bookingAccountId:patient,recipientType:member?'FAMILY_MEMBER':'SELF',clinicalSubjectType:member?'FAMILY_MEMBER':'SELF',clinicalSubjectId:member??patient,...(member?{familyMemberId:member}:{}),medications:proposed});
  it('resolves missing booking profile from exact appointment before screening', async () => {
    await expect(svc.checkInteractions('doctor', { appointmentId: appointment, medications: proposed }, ['DOCTOR'])).resolves.toMatchObject({patientProfileId:patient, familyMemberId:A, clinicalSubjectId:A});
    expect(access.verifyAccess).toHaveBeenCalledWith('doctor', patient, ['DOCTOR'], expect.objectContaining({familyMemberId:A, requireFullAccess:true}));
  });
  it('rejects missing booking profile and missing clinical context before retrieving history', async () => {
    await expect(svc.checkInteractions('doctor', { medications:proposed }, ['DOCTOR'])).rejects.toThrow(BadRequestException);
    expect(db.clinicalDiagnosis.findMany).not.toHaveBeenCalled();
  });
  it.each([[null,'Penicillin','Warfarin'],[A,'Cephalosporin allergy','Lisinopril'],[B,'Sulfa allergy','Clopidogrel']] as const)('screens exact scope %s',async(member,allergy,current)=>{
    const result=await svc.checkInteractions('doctor',body(member),['DOCTOR']);
    expect(result).toMatchObject({ screeningStatus:'COMPLETE',familyMemberId:member,clinicalSubjectId:member??patient });
    expect(result.allergyAlerts.map(a=>a.allergyMatched)).toEqual([allergy]);
    expect(result.interactions.some(i=>i.drugA===current||i.drugB===current)).toBe(true);
    const unrelated=['Warfarin','Lisinopril','Clopidogrel'].filter(n=>n!==current);
    expect(result.interactions.some(i=>unrelated.includes(i.drugA)||unrelated.includes(i.drugB))).toBe(false);
    expect(db.clinicalDiagnosis.findMany).toHaveBeenCalledWith(expect.objectContaining({where:expect.objectContaining({medicalRecord:{patientProfileId:patient,familyMemberId:member,isDeleted:false,status:'FINAL'}})}));
    expect(db.prescription.findMany).toHaveBeenCalledWith(expect.objectContaining({where:{patientProfileId:patient,familyMemberId:member,status:{in:['ACTIVE','VERIFIED']}}}));
    expect(db.patientProfile.findUnique).toHaveBeenCalledTimes(member===null?1:0);
    expect(access.verifyAccess).toHaveBeenCalledWith('doctor',patient,['DOCTOR'],expect.objectContaining({familyMemberId:member,requireFullAccess:true}));
  });
  it('rejects foreign, conflicting or missing subject before chart retrieval',async()=>{
    await expect(svc.checkInteractions('doctor',body(foreign),['DOCTOR'])).rejects.toThrow(ForbiddenException);
    await expect(svc.checkInteractions('doctor',{...body(A),clinicalSubjectId:patient},['DOCTOR'])).rejects.toThrow(BadRequestException);
    await expect(svc.checkInteractions('doctor',{...body(A),appointmentId:appointment,encounterId:encounter},['DOCTOR'])).rejects.toThrow(BadRequestException);
    await expect(svc.checkInteractions('doctor',{patientProfileId:patient,medications:proposed},['DOCTOR'])).rejects.toThrow(BadRequestException);
    await expect(svc.checkInteractions('patient-user',body(null),['PATIENT'])).rejects.toThrow(ForbiddenException);
    expect(db.clinicalDiagnosis.findMany).not.toHaveBeenCalled();
    expect(db.prescription.findMany).not.toHaveBeenCalled();
  });
  it('does not bypass consent',async()=>{
    (scope.verifySubjectConsentForClinician as jest.Mock).mockRejectedValueOnce(new ForbiddenException('Denied'));
    await expect(svc.checkInteractions('doctor',body(A),['DOCTOR'])).rejects.toThrow(ForbiddenException);
    expect(db.clinicalDiagnosis.findMany).not.toHaveBeenCalled();
  });
  it('does not expand record-only consent into entire subject history',async()=>{
    access.verifyAccess.mockRejectedValueOnce(new ForbiddenException('Record scope restricted'));
    await expect(svc.checkInteractions('doctor',body(A),['DOCTOR'])).rejects.toThrow(ForbiddenException);
    expect(db.clinicalDiagnosis.findMany).not.toHaveBeenCalled();
    expect(db.prescription.findMany).not.toHaveBeenCalled();
  });
  it('accepts actual web and app context DTO, rejects unsupported fields',async()=>{
    const pipe=new ValidationPipe({whitelist:true,forbidNonWhitelisted:true,transform:true});
    const parse=(value:object)=>pipe.transform(value,{type:'body',metatype:CheckDrugInteractionRequestDto});
    await expect(parse({ ...body(A), medications:[{drugName:'Synthetic item',dosage:'TEST',frequency:'TEST',route:'ORAL'}] })).resolves.toMatchObject({familyMemberId:A});
    await expect(parse({...body(B),appointmentId:appointment,encounterId:encounter,medications:[{drugName:'Synthetic',dosage:'TEST',form:'Tablet',frequency:'TEST',durationDays:1,instructions:'TEST'}]})).resolves.toMatchObject({familyMemberId:B});
    await expect(parse({...body(A),extra:true})).rejects.toThrow(BadRequestException);
    await expect(parse({...body(A),medications:[]})).rejects.toThrow(BadRequestException);
  });
  it('reports incomplete on missing history or outage, retaining available warnings',async()=>{
    db.clinicalDiagnosis.findMany.mockResolvedValueOnce([]);
    const missing=await svc.checkInteractions('doctor',{...body(A),medications:[{drugName:'Synthetic item'}]},['DOCTOR']);
    expect(missing).toMatchObject({screeningStatus:'INCOMPLETE',severity:'UNKNOWN',missingData:['ALLERGY_HISTORY_NOT_DOCUMENTED']});
    db.prescription.findMany.mockRejectedValueOnce(new Error('unavailable'));
    const partial=await svc.checkInteractions('doctor',body(A),['DOCTOR']);
    expect(partial.screeningStatus).toBe('INCOMPLETE');
    expect(partial.missingData).toContain('MEDICATION_DATA_UNAVAILABLE');
    expect(partial.allergyAlerts.length).toBe(1);
    db.clinicalDiagnosis.findMany.mockRejectedValueOnce(new Error('unavailable'));
    const self=await svc.checkInteractions('doctor',body(null),['DOCTOR']);
    expect(self.missingData).toContain('ALLERGY_DATA_UNAVAILABLE');
    expect(self.allergyAlerts.map(a=>a.allergyMatched)).toEqual(['Penicillin']);
  });
  it('does not use unverified historical SELF medications as current subject data',async()=>{
    db.prescription.findMany.mockResolvedValueOnce([{appointmentId:null,encounterId:null,encounter:null,items:[{drugName:'Warfarin'}]}]);
    const result=await svc.checkInteractions('doctor',{...body(null),medications:[{drugName:'Aspirin'}]},['DOCTOR']);
    expect(result.interactions).toEqual([]);
    expect(result.missingData).toContain('MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED');
    expect(result.screeningStatus).toBe('INCOMPLETE');
  });
  it('fails closed when the persisted appointment does not match the human subject', async () => {
    db.appointment.findMany.mockResolvedValueOnce([]);
    const result = await svc.checkInteractions('doctor', body(null), ['DOCTOR']);
    expect(db.appointment.findMany).toHaveBeenCalledWith(expect.objectContaining({ where: expect.objectContaining({ patientProfileId: patient, familyMemberId: null, petId: null, recipientType: 'SELF' }) }));
    expect(result.missingData).toContain('MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED');
    expect(result.screeningStatus).toBe('INCOMPLETE');
  });
});
