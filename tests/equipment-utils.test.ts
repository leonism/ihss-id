import { describe, expect, it } from 'vitest'
import {
  EquipmentValidationError,
  EQUIPMENT_TRANSITIONS,
  equipmentEtag,
  mapEquipmentTransitionError,
  parseEquipmentCreate,
  parseEquipmentPatch,
  parseEquipmentStatusInput,
} from '../server/utils/equipment'

const category = '30000000-0000-0000-0000-000000000001'

describe('equipment contract helpers', () => {
  it('parses a create payload and keeps server-owned fields out', () => {
    expect(parseEquipmentCreate({
      product_code: 'MON-001',
      serial_number: 'SN-001',
      product_name: 'Patient Monitor',
      category_id: category,
    })).toMatchObject({
      product_code: 'MON-001',
      serial_number: 'SN-001',
      product_name: 'Patient Monitor',
      category_id: category,
      facility_id: null,
      manufacture_date: null,
    })
    expect(() => parseEquipmentCreate({
      product_code: 'MON-001', serial_number: 'SN-001', product_name: 'Monitor',
      category_id: category, status: 'ACTIVE',
    })).toThrow(EquipmentValidationError)
  })

  it('rejects invalid warranty order and malformed dates', () => {
    expect(() => parseEquipmentCreate({
      product_code: 'MON-001', serial_number: 'SN-001', product_name: 'Monitor',
      category_id: category, manufacture_date: '2026-06-01', warranty_expiry: '2026-05-31',
    })).toThrow(EquipmentValidationError)
    expect(() => parseEquipmentCreate({
      product_code: 'MON-001', serial_number: 'SN-001', product_name: 'Monitor',
      category_id: category, manufacture_date: '2026-02-30',
    })).toThrow(EquipmentValidationError)
  })

  it('only accepts the explicit editable field allowlist', () => {
    expect(parseEquipmentPatch({ product_name: 'Monitor Pro' })).toEqual({ product_name: 'Monitor Pro' })
    expect(() => parseEquipmentPatch({ status: 'ACTIVE' })).toThrow(EquipmentValidationError)
    expect(() => parseEquipmentPatch({})).toThrow(EquipmentValidationError)
  })

  it('validates status reference pairs and bounded reasons', () => {
    expect(parseEquipmentStatusInput({ to_status: 'UNDER_MAINTENANCE', reason: 'Scheduled service' }).reason).toBe('Scheduled service')
    expect(() => parseEquipmentStatusInput({ to_status: 'UNDER_MAINTENANCE' })).not.toThrow()
    expect(() => parseEquipmentStatusInput({ to_status: 'ACTIVE', reference_type: 'PM' })).toThrow(EquipmentValidationError)
    expect(() => parseEquipmentStatusInput({ to_status: 'UNKNOWN' })).toThrow(EquipmentValidationError)
  })

  it('keeps the canonical transition map and status error mapping', () => {
    expect(EQUIPMENT_TRANSITIONS.PENDING_DELIVERY).toEqual(['ON_DELIVERY'])
    expect(EQUIPMENT_TRANSITIONS.ACTIVE).toContain('UNDER_MAINTENANCE')
    expect(equipmentEtag('2026-12-09T10:00:00.000Z')).toBe('"2026-12-09T10:00:00.000Z"')
    expect(mapEquipmentTransitionError({ code: '23514', message: 'LIFECYCLE_GATE: requires test' })).toBe('LIFECYCLE_GATE')
    expect(mapEquipmentTransitionError({ code: '42501' })).toBe('FORBIDDEN')
  })
})
