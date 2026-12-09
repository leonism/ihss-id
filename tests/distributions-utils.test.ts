import { describe, expect, it } from 'vitest'
import {
  DistributionValidationError,
  distributionEtag,
  mapDistributionError,
  parseDistributionCreate,
  parseDistributionPage,
  parseDistributionPatch,
  parseDistributionReceipt,
} from '../server/utils/distributions'

const facility = '20000000-0000-0000-0000-000000000001'
const equipment = 'a0000000-0000-0000-0000-000000000015'
const file = 'aa000000-0000-0000-0000-000000000099'

describe('distribution contract helpers', () => {
  it('parses a dispatch batch and normalizes optional fields', () => {
    expect(parseDistributionCreate({
      batch_code: 'BATCH-001',
      resi_number: 'RESI-001',
      carrier: ' Carrier ',
      facility_id: facility,
      dispatch_date: '2026-12-09',
      estimated_delivery_date: '2026-12-11',
      equipment_ids: [equipment],
    })).toEqual({
      batch_code: 'BATCH-001',
      resi_number: 'RESI-001',
      carrier: 'Carrier',
      facility_id: facility,
      dispatch_date: '2026-12-09',
      estimated_delivery_date: '2026-12-11',
      equipment_ids: [equipment],
    })
  })

  it('rejects client-owned lifecycle fields, duplicate equipment and invalid dates', () => {
    expect(() => parseDistributionCreate({
      batch_code: 'BATCH-001',
      resi_number: 'RESI-001',
      facility_id: facility,
      dispatch_date: '2026-12-09',
      equipment_ids: [equipment],
      status: 'SELESAI',
    })).toThrow(DistributionValidationError)
    expect(() => parseDistributionCreate({
      batch_code: 'BATCH-001',
      resi_number: 'RESI-001',
      facility_id: facility,
      dispatch_date: '2026-12-09',
      equipment_ids: [equipment, equipment],
    })).toThrow(DistributionValidationError)
    expect(() => parseDistributionCreate({
      batch_code: 'BATCH-001',
      resi_number: 'RESI-001',
      facility_id: facility,
      dispatch_date: '2026-02-30',
      equipment_ids: [equipment],
    })).toThrow(DistributionValidationError)
  })

  it('validates shipment metadata patches and requires an editable field', () => {
    expect(parseDistributionPatch({ carrier: 'JNE', resi_number: 'R-001' }))
      .toEqual({ carrier: 'JNE', resi_number: 'R-001' })
    expect(parseDistributionPatch({ estimated_delivery_date: null })).toEqual({ estimated_delivery_date: null })
    expect(() => parseDistributionPatch({})).toThrow(DistributionValidationError)
    expect(() => parseDistributionPatch({ status: 'SELESAI' })).toThrow(DistributionValidationError)
    expect(() => parseDistributionPatch({ estimated_delivery_date: '2026-02-30' })).toThrow(DistributionValidationError)
  })

  it('validates receiver fields and registered receipt file identity', () => {
    expect(parseDistributionReceipt({
      actual_delivery_date: '2026-12-10',
      receiver_name: 'Receiver Name',
      receiver_jabatan: 'Head of Facility',
      receiver_phone: '+62 812 3456 7890',
      receiver_email: 'receiver@example.test',
      receiver_notes: 'Received in good condition.',
      receipt_file_id: file,
    }).receipt_file_id).toBe(file)
    expect(() => parseDistributionReceipt({
      actual_delivery_date: '2026-12-10',
      receiver_name: 'R',
      receiver_jabatan: 'Head',
      receiver_phone: '123',
      receipt_file_id: file,
    })).toThrow(DistributionValidationError)
  })

  it('bounds pagination and keeps ETag/error mapping stable', () => {
    expect(parseDistributionPage(undefined, 1, 1000000)).toBe(1)
    expect(parseDistributionPage('25', 1, 100)).toBe(25)
    expect(() => parseDistributionPage('0', 1, 100)).toThrow(DistributionValidationError)
    expect(distributionEtag('2026-12-09T10:00:00.000Z')).toBe('"2026-12-09T10:00:00.000Z"')
    expect(mapDistributionError({ message: 'DISTRIBUTION_STALE' })).toBe('CONFLICT')
    expect(mapDistributionError({ message: 'DISTRIBUTION_RECEIPT_FORBIDDEN' })).toBe('FORBIDDEN')
    expect(mapDistributionError({ message: 'DISTRIBUTION_EQUIPMENT_NOT_ELIGIBLE' })).toBe('BUSINESS_RULE_VIOLATION')
  })
})
