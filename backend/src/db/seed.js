import { createApp } from '../app.js';

const app = createApp();
const { authService, studentService, classService } = app.services;

function makeDeterministicVector(seed) {
  const vec = [];
  for (let i = 0; i < 16; i++) {
    vec.push(Number(Math.sin(seed * (i + 1)).toFixed(6)));
  }
  return vec;
}

async function seed() {
  let faculty;
  try {
    const res = authService.registerFaculty({
      name: 'Dr. Ananya Rao',
      email: 'faculty@contineo.edu',
      password: 'Password@123',
      role: 'FACULTY',
      department: 'Computer Science',
    });
    faculty = res.faculty;
  } catch {
    const login = authService.loginFaculty({
      email: 'faculty@contineo.edu',
      password: 'Password@123',
    });
    faculty = login.faculty;
  }

  const demoStudents = [
    {
      name: 'Aarav Sharma',
      usn: '1CR21CS001',
      email: 'aarav.sharma@contineo.edu',
      seed: 1.1,
    },
    {
      name: 'Diya Nair',
      usn: '1CR21CS002',
      email: 'diya.nair@contineo.edu',
      seed: 2.7,
    },
    {
      name: 'Rohan Verma',
      usn: '1CR21CS003',
      email: 'rohan.verma@contineo.edu',
      seed: 4.3,
    },
  ];

  const enrolledIds = [];
  for (const s of demoStudents) {
    try {
      const reg = studentService.registerStudent({
        name: s.name,
        usn: s.usn,
        email: s.email,
        password: 'Student@123',
        consent_granted: true,
        face_vectors: [makeDeterministicVector(s.seed)],
      });
      enrolledIds.push(reg.student.student_id);
    } catch {
      // Already exists
    }
  }

  if (enrolledIds.length > 0) {
    try {
      classService.createClass(
        {
          class_code: 'CS501-A',
          class_name: 'Artificial Intelligence & Machine Learning',
          semester: 'Sem 5',
          student_ids: enrolledIds,
        },
        faculty.faculty_id
      );
    } catch {
      // Class already seeded
    }
  }

  console.log('Shared database seeded successfully:', app.config.dbPath);
  await app.close();
}

seed().catch(async (err) => {
  console.error('Seed failed:', err);
  await app.close();
  process.exit(1);
});
