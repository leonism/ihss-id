import { describe, expect, it } from 'vitest'
import { dashboardSectionsForRole } from '../server/utils/dashboard'

describe('role-scoped dashboard sections', () => {
  it('includes only sections allowed by the role permission matrix', () => {
    expect(dashboardSectionsForRole('FACILITY_ADMIN')).toEqual([
      'equipment', 'maintenance', 'tickets', 'distributions', 'facilities', 'notifications',
    ])
    expect(dashboardSectionsForRole('FIELD_ENGINEER')).toEqual([
      'equipment', 'maintenance', 'distributions', 'facilities', 'notifications',
    ])
    expect(dashboardSectionsForRole('DINAS_KESEHATAN')).toEqual([
      'equipment', 'maintenance', 'tickets', 'distributions', 'facilities', 'notifications',
    ])
  })

  it('does not grant dashboard data to unknown roles', () => {
    expect(dashboardSectionsForRole('UNKNOWN_ROLE')).toEqual([])
  })
})
