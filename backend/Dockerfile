FROM node:18-alpine

WORKDIR /app

COPY package*.json ./
RUN npm install

COPY . .

EXPOSE 5000

# ✅ Use npm start (which runs "node src/server.js")
CMD ["npm", "start"]