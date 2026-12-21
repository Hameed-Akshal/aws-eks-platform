import { createServer } from 'node:http';

const name = '${{ values.name }}';
const server = createServer((request, response) => {
  if (request.method !== 'GET' || request.url !== '/healthz') {
    response.writeHead(404).end();
    return;
  }
  response.writeHead(200, { 'Content-Type': 'application/json' });
  response.end(JSON.stringify({ service: name, status: 'ok' }));
});

server.listen(Number(process.env.PORT ?? 8080), '127.0.0.1', () => {
  console.log(server.address().port);
});
