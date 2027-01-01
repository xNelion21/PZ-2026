import { useState, type PropsWithChildren } from 'react'
import { Drawer, IconButton } from '@mui/material'
import {
  CalendarDays, Earth, LayoutDashboard, Menu, Route, Users, X,
} from 'lucide-react'
import { NavLink } from 'react-router'

const overview = {
  path: '/', label: 'Dashboard', icon: LayoutDashboard,
  heading: 'Tu pojawią się statystyki',
  description: 'W tym miejscu zobaczysz podsumowanie aktywności użytkowników i ich podróży.',
}

export const sections = [
  { path: '/users', label: 'Użytkownicy', icon: Users,
    heading: 'Lista użytkowników', description: 'Tutaj będzie można przeglądać konta użytkowników i nimi zarządzać.' },
  { path: '/trips', label: 'Podróże', icon: Route,
    heading: 'Lista podróży', description: 'Tutaj będzie można przeglądać podróże użytkowników i ich trasy.' },
  { path: '/countries', label: 'Państwa', icon: Earth,
    heading: 'Słownik państw', description: 'Tutaj będzie można zarządzać listą państw dostępną w aplikacji.' },
]

function Sidebar({ close }: { close?: () => void }) {
  return (
    <aside className="sidebar">
      <div className="brand">
        <img src="/compass.svg" alt="" width="44" height="44" />
        Dziennik podróży
        {close && <IconButton color="inherit" aria-label="Zamknij menu" onClick={close}><X /></IconButton>}
      </div>
      <nav aria-label="Menu główne">
        <span className="nav-label">Menu</span>
        {[overview, ...sections].map(({ path, label, icon: Icon }) => (
          <NavLink key={path} to={path} end onClick={close}>
            <Icon size={20} aria-hidden />{label}
          </NavLink>
        ))}
      </nav>
    </aside>
  )
}

export function Layout({ children }: PropsWithChildren) {
  const [open, setOpen] = useState(false)
  return (
    <div className="shell">
      <div className="desktop"><Sidebar /></div>
      <Drawer open={open} onClose={() => setOpen(false)}>
        <Sidebar close={() => setOpen(false)} />
      </Drawer>
      <div className="workspace">
        <header>
          <IconButton className="toggle" aria-label="Otwórz menu" onClick={() => setOpen(true)}><Menu /></IconButton>
          <span>Panel administracyjny</span>
        </header>
        <main>{children}</main>
      </div>
    </div>
  )
}

export function EmptyPage({ section }: { section: typeof overview }) {
  return (
    <>
      <div className="page-title">
        <h1>{section.label}</h1>
        <span><CalendarDays size={17} />{new Date().toLocaleDateString('pl-PL', { dateStyle: 'long' })}</span>
      </div>
      <section className="empty">
        <img src="/journey.svg" alt="" width="320" height="184" />
        <h2>{section.heading}</h2>
        <p>{section.description}</p>
      </section>
    </>
  )
}

export function Overview() {
  return <EmptyPage section={overview} />
}
