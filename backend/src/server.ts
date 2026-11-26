import { createServer } from 'http';
import { appHandler } from './app';

const PORT = process.env.PORT || 3000;

const server = createServer(appHandler);

server.listen(PORT, () => {
  console.log(`[Family Hub API] Server listening on port ${PORT}`);
});
