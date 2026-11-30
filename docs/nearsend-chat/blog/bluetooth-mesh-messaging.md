---
slug: bluetooth-mesh-messaging
title: What Is Bluetooth Mesh Messaging? How Offline Chat Apps Work
short: How Bluetooth mesh messaging works
description: How phones pass messages to each other over Bluetooth without internet: hops, store and forward, encryption, range and the honest limits.
date: 2026-11-30
image: /images/scene-stadium.jpg
image_alt: Two fans in a full stadium looking at a phone
keywords: bluetooth mesh network, bluetooth mesh messaging, how offline messaging works, mesh messaging app, peer to peer messaging without internet
---

# What is Bluetooth mesh messaging?

Most messaging apps feel like they send a message straight to your friend. In reality, every message makes a round trip through the internet: from your phone to a mast or router, to the company's servers, and back down to your friend's phone. Take away the internet and nothing moves.

Bluetooth mesh messaging takes a different route. Phones send messages directly to each other, and pass them along for others, so a message can cross a crowd, a street or a plane with no network at all. This article explains how that works, in plain language, and where its limits are.

> **The short answer:** in a Bluetooth mesh messenger, every phone running the app is both a user and a relay. Your phone sends a message to phones within Bluetooth range; they pass it on to the phones near them, and so on, until it reaches the person it is for. Private messages are encrypted so that the phones in between cannot read them.

## The building blocks

### Bluetooth Low Energy

Modern phones have Bluetooth Low Energy (BLE), the same radio that talks to your headphones and smartwatch. It uses little power and can run in the background. A messaging app uses it in two ways: phones **advertise** that they are running the app, and phones nearby **connect** to each other to exchange messages.

Range is short: roughly 10 to 50 metres from phone to phone, more in the open and less through walls, metal and crowds, because the human body absorbs the 2.4 GHz signal.

### Mesh: everyone is a relay

In a mesh network there is no centre. When your phone receives a message that is not for you, it passes it on to the other phones it is connected to. Each pass is called a **hop**. If there are enough phones with the app between you and your friend, the message hops across them.

Mesh apps limit the number of hops, so a message does not bounce around forever. In Nearsend Chat a message can make up to 5 hops. Each message also has a unique ID, so a phone that sees the same message twice ignores the copy instead of sending it again.

### Store and forward

Sometimes there is no path at all: your friend has walked out of range, or the phones in between have left. Instead of giving up, phones nearby keep the message and try again when the person comes back. In Nearsend Chat they keep it for up to 24 hours. This is called store and forward, and it is what makes mesh messaging work in places where people move around, like festivals and campsites.

## How a message travels, step by step

1. You write "Meet at the north gate?" to Maja.
2. Your phone encrypts it so that only Maja's phone can read it.
3. Your phone sends it to every phone with the app within range.
4. Those phones check the ID. It is new, it is not for them, and it has hops left, so they pass it on.
5. Maja's phone receives it, decrypts it and shows it. It sends back a small receipt, which travels the same way, so you see "Delivered".

## Is it private?

The phones that carry your message are strangers' phones, so encryption matters. In Nearsend Chat, private chats and groups are **end-to-end encrypted** with modern public-key cryptography: the relays only see scrambled data. You can confirm that you are talking to the right person by scanning each other's code when you meet.

Some messages are public on purpose: posts on the Nearby channel and SOS alarms are meant for everyone in range and are not encrypted.

Two honest caveats. First, Nearsend Chat has no accounts and no servers, but phones nearby can see that a phone running the app is present. Second, the app is new and has not yet been independently security audited, so do not rely on it where your safety depends on secrecy.

## "Bluetooth Mesh" is also a standard, and it is a different thing

You may come across "Bluetooth Mesh" as an official standard from the Bluetooth group. That standard is designed for smart buildings: light switches, sensors and lamps sending tiny commands to each other. Messaging apps like Nearsend Chat do not use it. They build their own mesh on top of Bluetooth Low Energy, because phones, people and chat messages behave very differently from light bulbs.

## When mesh messaging works well

- **Dense crowds**: festivals, stadiums and concerts, where thousands of phones are close and the mobile network is overloaded. See our guide to [staying in touch at a festival](/blog/festival-no-signal/).
- **Planes and trains**, where everyone is within a few rows. See [how to text on a plane without Wi-Fi](/blog/text-on-a-plane-without-wifi/).
- **Outages**, when masts lose power but neighbours are still close. See [staying in touch during a power outage](/blog/power-outage-communication/).
- **Groups outdoors** that stay fairly close together. See [hiking without signal](/blog/hiking-without-signal/).

## Where it falls short

- **Distance.** It cannot reach someone in another city without phones in between.
- **Density.** In an empty area, there may be no relays at all.
- **Everyone needs the app.** That includes the people you write to and, ideally, people around you.
- **Small messages.** Bluetooth is slow compared with the internet, so mesh apps are built for text, small photos and short voice notes, not video.
- **Background limits.** On iPhone, the app keeps working in the background, but if you swipe it away in the app switcher, iOS stops it until you open it again.

## Frequently asked questions

### What is a Bluetooth mesh network?

A network in which devices talk to each other over Bluetooth and pass messages along for one another, with no central server or router. In a mesh messaging app, every phone is both a user and a relay.

### How far can Bluetooth mesh messages travel?

Each hop covers roughly 10 to 50 metres. With several phones in between, a message can cover much more. Nearsend Chat allows up to 5 hops.

### Can people in the middle read my messages?

Not private ones. In Nearsend Chat, private chats and groups are end-to-end encrypted, so relaying phones only see scrambled data. Public channel posts and SOS alarms are not encrypted.

### Does Bluetooth mesh messaging need internet?

No. Phones talk directly over Bluetooth. That is why it works in airplane mode, in remote places and during outages.

### Is Bluetooth mesh the same as Wi-Fi Direct or AirDrop?

No. AirDrop and Wi-Fi Direct connect two nearby devices for a one-off transfer. A mesh messenger keeps many phones connected and passes chat messages through them, across several hops.
