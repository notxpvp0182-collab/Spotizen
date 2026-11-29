import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';
import { loadConfig } from './config.js';
import { LavalinkClient } from './lavalink.js';
import { StreamResolver } from './streamResolver.js';
import { createApiRouter } from './routes.js';
import { logError, logInfo } from './logger.js';

export function createApp(customConfig) {
  const config = customConfig || loadConfig();
  const app = express();

  app.set('trust proxy', 1);
  app.disable('x-powered-by');
  app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
  app.use(cors({ origin: config.corsOrigin }));
  app.use(express.json({ limit: '128kb' }));

  app.use(
    '/api',
    rateLimit({
      windowMs: 60 * 1000,
      max: 600,
      standardHeaders: true,
      legacyHeaders: false,
      skip: (req) => req.path.startsWith('/stream/') || req.path.startsWith('/download/') || req.path.startsWith('/update/download/')
    })
  );

  const lavalinkClient = new LavalinkClient(config.lavalink);
  const streamResolver = new StreamResolver({
    ytDlpBin: config.ytDlpBin,
    lavalinkClient
  });

  app.locals.streamResolver = streamResolver;
  app.use('/api', createApiRouter({ lavalinkClient, streamResolver, config }));

  app.use((_req, res) => {
    res.status(404).json({ error: 'Not found' });
  });

  app.use((err, req, res, _next) => {
    logError(`Express ${req.method} ${req.originalUrl}`, err);
    if (!res.headersSent) {
      res.status(500).json({ error: 'Internal server error' });
    }
  });

  return app;
}

export function startServer(customConfig) {
  const config = customConfig || loadConfig();
  const app = createApp(config);
  const server = app.listen(config.port, config.host, () => {
    logInfo(
      'Server',
      `Spotizen Backend v2.0 listening on http://${config.host}:${config.port} ` +
        `(Lavalink ${config.lavalink.identifier}: ${config.lavalink.host}:${config.lavalink.port})`
    );
    app.locals.streamResolver.warmUp().catch(() => {});
  });

  process.on('uncaughtException', (err) => {
    logError('uncaughtException', err);
  });
  process.on('unhandledRejection', (reason) => {
    logError('unhandledRejection', reason);
  });

  const shutdown = () => {
    server.close(() => process.exit(0));
  };
  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
  return server;
}
