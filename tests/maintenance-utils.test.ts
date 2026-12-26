import { describe, expect, it } from 'vitest'
import {
  isMaintenanceUuid,
  MaintenanceValidationError,
  parseMaintenanceCompletion,
  parseMaintenanceDate,
  parseMaintenancePage,
  todayWibDate,
} from '../server/utils/maintenance'

const file='b2000000-0000-0000-0000-000000000001'

describe('preventive maintenance contract helpers',()=>{
  it('accepts canonical UUIDs and the repository fixture UUID format',()=>{
    expect(isMaintenanceUuid(file)).toBe(true)
    expect(isMaintenanceUuid('not-a-uuid')).toBe(false)
  })

  it('parses a completion payload and normalizes optional notes',()=>{
    expect(parseMaintenanceCompletion({
      actual_date:'2026-12-15',
      proof_file_id:file,
      checklist:[
        {key:'visual',label:' Visual inspection ',result:'PASS'},
        {key:'power',label:'Power check',result:'FLAGGED',notes:' Connector needs replacement. '},
      ],
      notes:' Completed by technician. ',
    })).toEqual({
      actual_date:'2026-12-15',
      proof_file_id:file,
      checklist:[
        {key:'visual',label:'Visual inspection',result:'PASS'},
        {key:'power',label:'Power check',result:'FLAGGED',notes:'Connector needs replacement.'},
      ],
      notes:'Completed by technician.',
    })
  })

  it('rejects invalid dates, UUIDs and unknown request fields',()=>{
    expect(()=>parseMaintenanceDate('2026-02-30')).toThrow(MaintenanceValidationError)
    expect(()=>parseMaintenanceCompletion({
      actual_date:'2026-12-15',proof_file_id:'bad',checklist:[{key:'x',label:'Valid item',result:'PASS'}],
    })).toThrow(MaintenanceValidationError)
    expect(()=>parseMaintenanceCompletion({
      actual_date:'2026-12-15',proof_file_id:file,checklist:[{key:'x',label:'Valid item',result:'PASS'}],status:'SELESAI',
    })).toThrow(MaintenanceValidationError)
  })

  it('requires a non-empty checklist with unique keys',()=>{
    expect(()=>parseMaintenanceCompletion({actual_date:'2026-12-15',proof_file_id:file,checklist:[]})).toThrow(MaintenanceValidationError)
    expect(()=>parseMaintenanceCompletion({
      actual_date:'2026-12-15',proof_file_id:file,
      checklist:[
        {key:'visual',label:'Visual inspection',result:'PASS'},
        {key:'visual',label:'Power check',result:'PASS'},
      ],
    })).toThrow(MaintenanceValidationError)
  })

  it('requires notes for flagged items and bounds notes and labels',()=>{
    expect(()=>parseMaintenanceCompletion({
      actual_date:'2026-12-15',proof_file_id:file,
      checklist:[{key:'visual',label:'Visual inspection',result:'FLAGGED'}],
    })).toThrow(MaintenanceValidationError)
    expect(()=>parseMaintenanceCompletion({
      actual_date:'2026-12-15',proof_file_id:file,
      checklist:[{key:'visual',label:'Visual inspection',result:'PASS',notes:'x'.repeat(2001)}],
    })).toThrow(MaintenanceValidationError)
    expect(()=>parseMaintenanceCompletion({
      actual_date:'2026-12-15',proof_file_id:file,checklist:[{key:'visual',label:'x',result:'PASS'}],
    })).toThrow(MaintenanceValidationError)
  })

  it('rejects unknown checklist fields and invalid result values',()=>{
    expect(()=>parseMaintenanceCompletion({
      actual_date:'2026-12-15',proof_file_id:file,
      checklist:[{key:'visual',label:'Visual inspection',result:'PASS',status:'done'}],
    })).toThrow(MaintenanceValidationError)
    expect(()=>parseMaintenanceCompletion({
      actual_date:'2026-12-15',proof_file_id:file,
      checklist:[{key:'visual',label:'Visual inspection',result:'UNKNOWN'}],
    })).toThrow(MaintenanceValidationError)
  })

  it('formats PM dates in Asia/Jakarta rather than the runtime timezone',()=>{
    expect(todayWibDate(new Date('2026-12-25T18:00:00.000Z'))).toBe('2026-12-26')
  })

  it('bounds pagination',()=>{
    expect(parseMaintenancePage(undefined,1,1000000)).toBe(1)
    expect(parseMaintenancePage('25',1,100)).toBe(25)
    expect(()=>parseMaintenancePage('0',1,100)).toThrow(MaintenanceValidationError)
    expect(()=>parseMaintenancePage('101',1,100)).toThrow(MaintenanceValidationError)
  })
})
