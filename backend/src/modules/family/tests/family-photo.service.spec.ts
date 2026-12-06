import { FamilyPhotoService, FAMILY_PHOTO_LIMIT } from '../application/use-cases/family-photo.service';
import { BadRequestException, ForbiddenException, NotFoundException, PayloadTooLargeException } from '@nestjs/common';
import * as fs from 'node:fs/promises';

jest.mock('node:fs/promises', () => ({ mkdir: jest.fn(), writeFile: jest.fn(), readFile: jest.fn(), unlink: jest.fn() }));
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4//8/AAX+Av4N70a4AAAAAElFTkSuQmCC','base64');
const webp = Buffer.from('UklGRiQAAABXRUJQVlA4IBgAAAAwAQCdASoBAAEAAUAmJaQAA3AA/vz0AAA=','base64');
const jpg = Buffer.from('/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAABAAEDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD3+iiigD//2Q==','base64');

describe('Family profile photo (separate from clinical storage)',()=>{
  const member = { id:'family-a', patientProfileId:'guardian-profile', photoKey:null as string|null,status:'ACTIVE',patientProfile:{userId:'guardian-user'} };
  let db:any, service:FamilyPhotoService;
  beforeEach(()=>{jest.clearAllMocks(); member.photoKey=null; db={familyMember:{findUnique:jest.fn().mockResolvedValue(member),updateMany:jest.fn().mockResolvedValue({count:1})}};service=new FamilyPhotoService(db);});
  it.each([['image/png',png],['image/jpeg',jpg],['image/webp',webp]])('accepts actual %s and binds only exact member',async(mimetype,buffer)=>{
    await expect(service.upload('guardian-user','family-a',{mimetype,buffer})).resolves.toEqual({id:'family-a',photoUrl:'/api/v1/family/members/family-a/photo'});
    expect(db.familyMember.updateMany).toHaveBeenCalledWith(expect.objectContaining({where:expect.objectContaining({id:'family-a',patientProfileId:'guardian-profile',photoKey:null})}));
    expect(fs.writeFile).toHaveBeenCalledWith(expect.stringContaining('family-photos'),buffer,{flag:'wx'});
  });
  it('rejects missing, forged MIME, malformed and oversized image',async()=>{
    await expect(service.upload('guardian-user','family-a')).rejects.toThrow(BadRequestException);
    await expect(service.upload('guardian-user','family-a',{mimetype:'image/jpeg',buffer:png})).rejects.toThrow(BadRequestException);
    await expect(service.upload('guardian-user','family-a',{mimetype:'image/png',buffer:png.subarray(0,20)})).rejects.toThrow(BadRequestException);
    await expect(service.upload('guardian-user','family-a',{mimetype:'image/png',buffer:Buffer.alloc(FAMILY_PHOTO_LIMIT+1)})).rejects.toThrow(PayloadTooLargeException);
    expect(fs.writeFile).not.toHaveBeenCalled();
  });
  it('denies cross-account upload/read/remove and missing member without fallback',async()=>{
    await expect(service.upload('other','family-a',{mimetype:'image/png',buffer:png})).rejects.toThrow(ForbiddenException);
    await expect(service.retrieve('other','family-a')).rejects.toThrow(ForbiddenException);
    await expect(service.remove('other','family-a')).rejects.toThrow(ForbiddenException);
    db.familyMember.findUnique.mockResolvedValueOnce(null);
    await expect(service.upload('guardian-user','missing',{mimetype:'image/png',buffer:png})).rejects.toThrow(NotFoundException);
    expect(fs.writeFile).not.toHaveBeenCalled(); expect(db.familyMember.updateMany).not.toHaveBeenCalled();
  });
  it('retrieves exact image and replaces or removes only after association succeeds',async()=>{
    await expect(service.retrieve('guardian-user','family-a')).rejects.toThrow(NotFoundException);
    member.photoKey='family-a-old.png'; (fs.readFile as jest.Mock).mockResolvedValue(png);
    await expect(service.retrieve('guardian-user','family-a')).resolves.toEqual({bytes:png,mime:'image/png'});
    await service.upload('guardian-user','family-a',{mimetype:'image/png',buffer:png});
    expect(fs.unlink).toHaveBeenCalledWith(expect.stringContaining('family-a-old.png'));
    await expect(service.remove('guardian-user','family-a')).resolves.toEqual({id:'family-a',photoUrl:null});
    expect(db.familyMember.updateMany).toHaveBeenLastCalledWith(expect.objectContaining({data:{photoKey:null}}));
  });
  it('failed association preserves previous photo and cleans only new file',async()=>{
    member.photoKey='family-a-old.png'; db.familyMember.updateMany.mockRejectedValueOnce(new Error('DB unavailable'));
    await expect(service.upload('guardian-user','family-a',{mimetype:'image/png',buffer:png})).rejects.toThrow('DB unavailable');
    expect(fs.unlink).toHaveBeenCalledTimes(1); expect(fs.unlink).not.toHaveBeenCalledWith(expect.stringContaining('family-a-old.png'));
  });
});
