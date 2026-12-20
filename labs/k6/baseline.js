// LAB-001. The runner supplies a loopback origin or a confirmed lab hostname.
import http from 'k6/http';
import exec from 'k6/execution';
import { check } from 'k6';
import { Counter, Rate, Trend } from 'k6/metrics';

const colors = ['green', 'red', 'yellow'];
const split = __ENV.LAB_SPLIT === 'true';
const observed = {};
if (split) {
  for (const color of colors) observed[color] = new Counter(color + '_hits');
}
const origin = __ENV.LAB_ORIGIN;
const environment = __ENV.LAB_ENV;
const rate = Number(__ENV.LAB_RPS);
const seconds = Number(__ENV.LAB_SECONDS);
const latencyLimit = Number(__ENV.LAB_P95_MS);
const maxErrorPercent = Number(__ENV.LAB_ERROR_PERCENT);

if (!Number.isInteger(rate) || rate < 1 || rate > 30 ||
    !Number.isInteger(seconds) || seconds < 3 || seconds > 120 ||
    !Number.isInteger(latencyLimit) || latencyLimit < 1 || latencyLimit > 3000 ||
    !Number.isInteger(maxErrorPercent) || maxErrorPercent < 1 || maxErrorPercent > 10) {
  throw new Error('Invalid limits. Use the LAB-001 runner.');
}
const local = environment === 'local' && /^http:\/\/127\.0\.0\.1:[0-9]+$/.test(origin);
const lab = ['dev', 'stage'].includes(environment) &&
  /^https:\/\/[a-z0-9.-]+$/.test(origin) && origin === 'https://' + __ENV.LAB_CONFIRM_HOST;
if (!(local || lab) || (split && !local)) throw new Error('Missing or unconfirmed LAB-001 target');

const failed = new Rate('lab_failed');
const metrics = {};
const errorGate = { threshold: 'rate<' + maxErrorPercent / 100, abortOnFail: true, delayAbortEval: '2s' };
const thresholds = {
  lab_failed: [errorGate],
  dropped_iterations: ['count==0'],
};
for (const color of (split ? ['split'] : colors)) {
  metrics[color] = {
    requests: new Counter(color + '_requests'),
    duration: new Trend(color + '_latency_ms', true),
    failed: new Rate(color + '_failed'),
    transport: new Counter(color + '_transport_errors'),
    status: new Counter(color + '_http_errors'),
    content: new Counter(color + '_content_errors'),
  };
  thresholds[color + '_requests'] = ['count>0'];
  thresholds[color + '_latency_ms'] = ['p(95)<' + latencyLimit];
  thresholds[color + '_failed'] = [errorGate];
}

export const options = {
  scenarios: {
    colors: {
      executor: 'constant-arrival-rate',
      rate, timeUnit: '1s', duration: seconds + 's',
      preAllocatedVUs: Math.min(10, rate * 2), maxVUs: 30, gracefulStop: '4s',
    },
  },
  maxRedirects: 0,
  thresholds,
  tags: { environment, test: 'lab-001' },
};

export default function () {
  // k6 can schedule an iteration exactly on the duration boundary.
  const index = exec.scenario.iterationInTest;
  if (index >= rate * seconds) return;
  const color = split ? 'split' : colors[index % colors.length];
  const path = split ? '/split' : '/' + color + '/index.html';
  const response = http.get(origin + path, {
    tags: { color, name: path }, timeout: '3s',
    headers: { 'X-Synthetic-Test': 'LAB-001', 'User-Agent': 'color-app-k6/LAB-001' },
  });
  const title = /<title>\s*([^<]+?)\s*<\/title>/i.exec(response.body || '');
  const actual = title && title[1].toLowerCase();
  const correct = split ? colors.includes(actual) : actual === color;
  if (split) {
    for (const name of colors) observed[name].add(response.status === 200 && actual === name ? 1 : 0);
  }
  const ok = check(response, {
    'HTTP 200': r => r.status === 200,
    'expected color title': () => correct,
  }, { color });
  const m = metrics[color];
  m.requests.add(1);
  m.duration.add(response.timings.duration);
  m.transport.add(response.status === 0 ? 1 : 0);
  m.status.add(response.status !== 0 && response.status !== 200 ? 1 : 0);
  m.content.add(response.status === 200 && !correct ? 1 : 0);
  m.failed.add(!ok);
  failed.add(!ok);
}

export function handleSummary(data) {
  return { 'summary.json': JSON.stringify(data) };
}
