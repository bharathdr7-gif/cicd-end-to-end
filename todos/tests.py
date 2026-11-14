from django.test import TestCase
from django.urls import reverse
from .models import Todo


class TodoModelTest(TestCase):

    def test_create_todo(self):
        todo = Todo.objects.create(title="Learn Jenkins")

        self.assertEqual(todo.title, "Learn Jenkins")
        self.assertFalse(todo.isCompleted)


class TodoViewTest(TestCase):

    def test_todo_list_page(self):
        response = self.client.get(reverse('todos:index'))

        self.assertEqual(response.status_code, 200)

    def test_add_todo(self):
        response = self.client.post(
            reverse('todos:add'),
            {'title': 'Learn Docker'}
        )

        self.assertEqual(response.status_code, 302)
        self.assertTrue(
            Todo.objects.filter(title='Learn Docker').exists()
        )

    def test_delete_todo(self):
        todo = Todo.objects.create(title="Learn Kubernetes")

        response = self.client.get(
            reverse('todos:delete', args=[todo.id])
        )

        self.assertEqual(response.status_code, 302)
        self.assertFalse(Todo.objects.filter(id=todo.id).exists())

    def test_update_todo(self):
        todo = Todo.objects.create(title="Learn Terraform")

        response = self.client.post(
            reverse('todos:update', args=[todo.id]),
            {'isCompleted': 'on'}
        )

        todo.refresh_from_db()

        self.assertEqual(response.status_code, 302)
        self.assertTrue(todo.isCompleted)
