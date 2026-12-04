import { createApp } from './app.js';

const { server, config, close } = createApp();

server.listen(config.port, () => {
  console.log(
    `Contineo AI Classroom Attendance API listening on http://localhost:${config.port}`
  );
  console.log(`Shared database path: ${config.dbPath}`);
});

for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, async () => {
    await close();
    process.exit(0);
  });
}
