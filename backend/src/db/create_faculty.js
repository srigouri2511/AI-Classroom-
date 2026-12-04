import { createApp } from '../app.js';

function parseArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i++) {
    const token = argv[i];
    if (token.startsWith('--')) {
      const key = token.slice(2);
      const val = argv[i + 1];
      if (val && !val.startsWith('--')) {
        args[key] = val;
        i++;
      }
    }
  }
  return args;
}

async function run() {
  const args = parseArgs(process.argv.slice(2));
  const name = args.name;
  const email = args.email;
  const password = args.password;

  if (!name || !email || !password) {
    console.error(
      'Usage: npm run create-faculty -- --name "Dr. Name" --email "email@contineo.edu" --password "YourPassword"'
    );
    process.exit(1);
  }

  const app = createApp();
  try {
    const { faculty } = app.services.authService.registerFaculty({
      name,
      email,
      password,
      role: 'FACULTY',
    });
    console.log('Faculty account created in shared database:');
    console.log(JSON.stringify(faculty, null, 2));
  } finally {
    await app.close();
  }
}

run().catch((err) => {
  console.error('Failed to create faculty account:', err.message);
  process.exit(1);
});
