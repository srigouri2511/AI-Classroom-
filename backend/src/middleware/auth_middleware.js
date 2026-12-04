import { ForbiddenError } from '../utils/errors.js';

export const FACULTY_ROLES = ['FACULTY', 'HOD', 'ADMIN'];

export function requireAuth(authService, req) {
  const claims = authService.authenticateHeader(req.headers.authorization);
  req.user = claims;
  return claims;
}

export function requireRoles(authService, req, allowedRoles) {
  const claims = requireAuth(authService, req);
  if (!allowedRoles.includes(claims.role)) {
    throw new ForbiddenError('You do not have permission to access this resource');
  }
  return claims;
}

export function requireSelfOrFaculty(authService, req, targetStudentId) {
  const claims = requireAuth(authService, req);
  if (FACULTY_ROLES.includes(claims.role)) {
    return claims;
  }
  if (claims.role === 'STUDENT' && claims.sub === targetStudentId) {
    return claims;
  }
  throw new ForbiddenError('Access restricted to the student owner or faculty');
}
