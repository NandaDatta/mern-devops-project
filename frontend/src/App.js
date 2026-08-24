// frontend/src/App.js
import React, { useState, useEffect } from 'react';
import axios from 'axios';

// ✅ Use relative URL (will work through nginx proxy)
const API_URL = '/api';

function App() {
  const [tasks, setTasks] = useState([]);
  const [newTask, setNewTask] = useState('');
  const [status, setStatus] = useState('Loading...');

  useEffect(() => {
    fetchTasks();
    checkHealth();
  }, []);

  const checkHealth = async () => {
    try {
      const response = await axios.get(`${API_URL}/health`);
      setStatus(response.data.message);
    } catch (error) {
      console.error('Health check error:', error);
      setStatus('Backend not reachable');
    }
  };

  const fetchTasks = async () => {
    try {
      const response = await axios.get(`${API_URL}/tasks`);
      setTasks(response.data);
    } catch (error) {
      console.error('Error fetching tasks:', error);
    }
  };

  const addTask = async (e) => {
    e.preventDefault();
    if (!newTask.trim()) return;
    
    try {
      await axios.post(`${API_URL}/tasks`, { title: newTask });
      setNewTask('');
      fetchTasks();
    } catch (error) {
      console.error('Error adding task:', error);
    }
  };

  return (
    <div style={{ padding: '20px', fontFamily: 'Arial' }}>
      <h1>📝 MERN Task Manager</h1>
      <p>Backend Status: <strong>{status}</strong></p>
      
      <form onSubmit={addTask}>
        <input
          type="text"
          value={newTask}
          onChange={(e) => setNewTask(e.target.value)}
          placeholder="Enter a task..."
          style={{ padding: '10px', width: '300px', marginRight: '10px' }}
        />
        <button type="submit" style={{ padding: '10px 20px' }}>
          Add Task
        </button>
      </form>

      <h2>Tasks ({tasks.length})</h2>
      <ul>
        {tasks.map(task => (
          <li key={task._id} style={{ margin: '10px 0' }}>
            {task.title} {task.completed && '✅'}
          </li>
        ))}
      </ul>
    </div>
  );
}

export default App;