import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';
import { loadConfig } from './config.js';
import { LavalinkClient } from './lavalink.js';
import { StreamResolver } from './streamResolver.js';
import { createApiRouter } from './routes.js';

export function createApp(customConfig) {
  const config = customConfig || loadConfig();
  const app = express();

  app.disable('x-powered-by');
  app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
  app.use(cors({ origin: config.corsOrigin }));
  app.use(express.json({ limit: '64kb' }));

  app.use(
    '/api',
    rateLimit({
      windowMs: 60 * 1000,
      max: 180,
      standardHeaders: true,
      legacyHeaders: false
    })
  );

  const lavalinkClient = new LavalinkClient(config.lavalink);
  const streamResolver = new StreamResolver({
    ytDlpBin: config.ytDlpBin,
    lavalinkClient
  });

  app.use('/api', createApiRouter({ lavalinkClient, streamResolver, config }));

  app.use((_req, res) => {
    res.status(404).json({ error: 'Not found' });
  });

  return app;
}

const isMain = import.meta.url === `file://${process.argv[1]}`;
if (isMain) {
  const config = loadConfig();
  const app = createApp(config);
  const server = app.listen(config.port, config.host, () => {
    // Never log LAVALINK_PASSWORD
    console.log(
      `Spitizen Backend listening on http://${config.host}:${config.port} ` +
        `(Lavalink ${config.lavalink.identifier}: ${config.lavalink.host}:${config.lavalink.port})`
    );
  });

  const shutdown = () => {
    server.close(() => process.exit(0));
  };
  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
}
