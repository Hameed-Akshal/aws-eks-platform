import { createApp } from '@backstage/frontend-defaults';
import '@backstage/ui/css/styles.css';
import ReactDOM from 'react-dom/client';

const app = createApp();
ReactDOM.createRoot(document.getElementById('root')!).render(app.createRoot());
