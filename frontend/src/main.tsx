import '@fontsource-variable/onest'
import { createRoot } from 'react-dom/client'
import { Admin, CustomRoutes } from 'react-admin'
import { Navigate, Route } from 'react-router'
import { dataProvider } from './dataProvider'
import { Layout, Overview, sections, EmptyPage } from './Layout'
import './styles.css'

const theme = {
  palette: {
    primary: { main: '#195B48' },
    background: { default: '#F9F8F2', paper: '#FFFEF9' },
    text: { primary: '#18322B', secondary: '#536961' },
    divider: '#D9E1D7',
  },
  typography: { fontFamily: '"Onest Variable", sans-serif' },
}

createRoot(document.getElementById('root')!).render(
  <Admin
    title="Dziennik podróży"
    theme={theme}
    darkTheme={null}
    layout={Layout}
    dashboard={Overview}
    loginPage={false}
    dataProvider={dataProvider}
    disableTelemetry
  >
    <CustomRoutes>
      {sections.map(section => (
        <Route key={section.path} path={section.path} element={<EmptyPage section={section} />} />
      ))}
      <Route path="*" element={<Navigate to="/" replace />} />
    </CustomRoutes>
  </Admin>,
)
